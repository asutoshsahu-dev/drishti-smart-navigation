import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/widgets/drishti_logo_mark.dart';
import '../../../core/services/auth_storage_service.dart';
import '../../../core/widgets/onboarding_step_bar.dart';
import '../auth_controller.dart';

/// Drishti Caregiver Portal Login Screen
///
/// Clean, modern, and spacious sign-in screen matching the design specifications:
/// - Soft subtle gradient background (off-white top to faint warm tint bottom)
/// - Top-left back arrow navigation
/// - Centered Drishti logo squircle with soft shadow
/// - Bold dark navy "DRISHTI" title and royal blue "Caregiver Portal" subtitle
/// - Large rounded white container card with soft drop shadow containing:
///   - Email Address label and light-gray input field with envelope icon
///   - Password label and light-gray input field with padlock & toggleable visibility icon
///   - "Remember me" checkbox and "Forgot Password?" link
/// - Full-width royal blue "Sign In as Caregiver →" button
/// - "Don't have an account? Register Now" subtle prompt
/// - Minimalist bottom footer: "Navigate Freely. Live Independently."
class LoginScreen extends ConsumerStatefulWidget {
  final String? initialEmail;
  const LoginScreen({super.key, this.initialEmail});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _emailController;
  late final TextEditingController _passwordController;
  final _emailFocusNode = FocusNode();
  final _passwordFocusNode = FocusNode();
  bool _obscurePassword = true;
  bool _rememberMe = true;
  bool _isSubmitting = false;
  bool _isButtonPressed = false;

  @override
  void initState() {
    super.initState();
    _rememberMe = AuthStorageService.getRememberMe();

    final registered = widget.initialEmail;
    final savedEmail = AuthStorageService.getSavedEmail();

    if (registered != null && registered.isNotEmpty) {
      _emailController = TextEditingController(text: registered);
      _passwordController = TextEditingController();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Row(
                children: [
                  Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Registration complete! Please sign in with your credentials.',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              backgroundColor: AppColors.primary500,
              duration: const Duration(seconds: 4),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          );
        }
      });
    } else if (savedEmail != null && savedEmail.isNotEmpty) {
      _emailController = TextEditingController(text: savedEmail);
      _passwordController = TextEditingController();
    } else {
      _emailController = TextEditingController();
      _passwordController = TextEditingController();
    }

    _emailFocusNode.addListener(() {
      if (mounted) setState(() {});
    });
    _passwordFocusNode.addListener(() {
      if (mounted) setState(() {});
    });

    _emailController.addListener(() {
      if (!mounted) return;
      if (ref.read(authControllerProvider).errorMessage != null) {
        ref.read(authControllerProvider.notifier).clearError();
      }
      setState(() {});
    });
    _passwordController.addListener(() {
      if (!mounted) return;
      if (ref.read(authControllerProvider).errorMessage != null) {
        ref.read(authControllerProvider.notifier).clearError();
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(authControllerProvider.notifier).clearError();
      }
    });
  }

  @override
  void dispose() {
    _emailFocusNode.dispose();
    _passwordFocusNode.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    if (_isSubmitting) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSubmitting = true);

    final email = _emailController.text.trim();
    final password = _passwordController.text;

    final success = await ref
        .read(authControllerProvider.notifier)
        .signIn(
          email,
          password,
          rememberMe: _rememberMe,
        );

    if (!mounted) return;

    if (success) {
      await AuthStorageService.setRememberMe(_rememberMe, email: email);
      if (mounted) {
        context.go('/dashboard');
      }
    } else {
      setState(() => _isSubmitting = false);
    }
  }

  Widget _buildAdminContactRow(
    BuildContext context, {
    required IconData icon,
    required Color accentColor,
    required String label,
    required String value,
    required String copyValue,
    required String tooltip,
    required String snackMessage,
    required Color subtextColor,
  }) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: accentColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            icon,
            color: accentColor,
            size: 20,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: subtextColor,
                ),
              ),
              const SizedBox(height: 2),
              SelectableText(
                value,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: accentColor,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: tooltip,
          icon: const Icon(Icons.copy_rounded, size: 18),
          color: accentColor,
          onPressed: () {
            final snackDark =
                Theme.of(context).brightness == Brightness.dark;
            Clipboard.setData(ClipboardData(text: copyValue));
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  snackMessage,
                  style: TextStyle(
                    color: AppColors.onPrimaryFor(snackDark),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                backgroundColor: accentColor,
                behavior: SnackBarBehavior.floating,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildLoginField({
    required bool isDark,
    required String label,
    required TextEditingController controller,
    required FocusNode focusNode,
    required IconData prefixIcon,
    required String hintText,
    required Color labelColor,
    required Color fieldBg,
    required Color iconColor,
    required Color fieldTextColor,
    required String? Function(String?) validator,
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
    bool obscureText = false,
    ValueChanged<String>? onSubmitted,
    Widget? suffixIcon,
  }) {
    final focusColor = AppColors.primaryFor(isDark);
    final isFocused = focusNode.hasFocus;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: isFocused ? focusColor : labelColor,
          ),
        ),
        const SizedBox(height: 6),
        FormField<String>(
          initialValue: controller.text,
          validator: validator,
          builder: (field) {
            final hasError = field.hasError;
            final dangerColor = AppColors.dangerFor(isDark);
            final borderColor = hasError
                ? dangerColor
                : (isFocused
                    ? focusColor
                    : (isDark
                        ? AppColors.cardBorderDark
                        : AppColors.cardBorderLight));

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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
                              color: (hasError ? dangerColor : focusColor)
                                  .withValues(alpha: 0.14),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ]
                        : null,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 0,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        prefixIcon,
                        color: hasError
                            ? dangerColor
                            : (isFocused ? focusColor : iconColor),
                        size: 19,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          focusNode: focusNode,
                          controller: controller,
                          obscureText: obscureText,
                          cursorColor: hasError ? dangerColor : focusColor,
                          cursorWidth: 2.0,
                          keyboardType: keyboardType,
                          textInputAction: textInputAction,
                          onSubmitted: onSubmitted,
                          onChanged: (val) => field.didChange(val),
                          style: TextStyle(
                            color: fieldTextColor,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w500,
                          ),
                          decoration: InputDecoration(
                            filled: false,
                            fillColor: Colors.transparent,
                            hintText: hintText,
                            hintStyle: const TextStyle(
                              color: AppColors.slate500,
                              fontSize: 14,
                            ),
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            errorBorder: InputBorder.none,
                            focusedErrorBorder: InputBorder.none,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 12,
                            ),
                          ),
                        ),
                      ),
                      ?suffixIcon,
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
                            field.errorText ?? '',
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
        ),
      ],
    );
  }

  void _showForgotPasswordSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ForgotPasswordSheet(
        initialEmail: _emailController.text.trim(),
        buildContactRow: _buildAdminContactRow,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final isLoading = _isSubmitting || authState.isLoading;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final bgGradient = isDark ? AppColors.bgGradientDark : AppColors.bgGradientLight;

    final cardBg = isDark ? AppColors.surfaceDark : AppColors.surfaceLight;
    final cardBorder = isDark
        ? AppColors.cardBorderDark
        : AppColors.cardBorderLight;
    final cardShadow = [
      BoxShadow(
        color: AppColors.slate950.withValues(alpha: isDark ? 0.35 : 0.05),
        blurRadius: 16,
        offset: const Offset(0, 5),
      ),
    ];

    final fieldBg = isDark
        ? AppColors.slate900
        : AppColors.surfaceInsetLight;
    final fieldTextColor = isDark ? AppColors.slate50 : AppColors.slate900;
    final labelColor = isDark
        ? AppColors.slate400
        : AppColors.slate600;
    final iconColor = isDark
        ? AppColors.slate400
        : AppColors.slate700;

    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(gradient: bgGradient),
        child: SafeArea(
          child: Column(
            children: [
              // ── Fixed Clean Top Bar (Back + Skip to Homepage) ───────────────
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
                      tooltip: 'Back to Welcome',
                      onPressed: () {
                        if (context.canPop()) {
                          context.pop();
                        } else {
                          context.go('/welcome');
                        }
                      },
                    ),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          onPressed: isLoading
                              ? null
                              : () {
                                  HapticFeedback.lightImpact();
                                  ref
                                      .read(authControllerProvider.notifier)
                                      .skipToHomepage();
                                  context.go('/dashboard');
                                },
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.primaryFor(isDark),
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
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final isCompactWidth = constraints.maxWidth < 360;
                    final isCompactHeight = constraints.maxHeight < 640;
                    final isTablet = constraints.maxWidth >= 600;
                    final topOffset = isTablet
                        ? (constraints.maxHeight * 0.05).clamp(18.0, 38.0)
                        : (isCompactHeight ? 6.0 : 16.0);
                    final beforeFooterGap = isCompactHeight ? 18.0 : 30.0;

                    return SingleChildScrollView(
                      physics: const ClampingScrollPhysics(),
                      padding: EdgeInsets.fromLTRB(
                        isCompactWidth ? 16 : 22,
                        topOffset,
                        isCompactWidth ? 16 : 22,
                        isCompactHeight ? 14 : 24,
                      ),
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 440),
                          child: Form(
                            key: _formKey,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment:
                                  CrossAxisAlignment.stretch,
                              children: [

                            // ── 1. LOGO SQUIRCLE ─────────────────────────────
                            Center(
                              child: DrishtiLogoMark(
                                size: isCompactHeight ? 64 : 76,
                                borderRadius: 20,
                              ),
                            ),
                            const SizedBox(height: 10),

                                // ── 2. APP NAME & PORTAL SUBTITLE ─────────────────
                                Text(
                                  'DRISHTI',
                                  style: TextStyle(
                                    fontFamily: 'Roboto',
                                    fontSize: 28,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 2.0,
                                    color: isDark ? AppColors.slate50 : AppColors.slate900,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Guardian Portal',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 0.2,
                                    color: AppColors.primaryFor(isDark),
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                                if (widget.initialEmail != null &&
                                    widget.initialEmail!.isNotEmpty) ...[
                                  const SizedBox(height: 16),
                                  const OnboardingStepBar(
                                    currentStep: 1,
                                    totalSteps: 2,
                                    stepTitle: 'Sign in once',
                                    helperText:
                                        'Account ready! Sign in to continue, or skip to Homepage.',
                                    completedStepsLabel: 'Account created ✓',
                                  ),
                                ],
                                // ── Error Banner (if any) ─────────────────────────
                                if (authState.errorMessage != null) ...[
                                  const SizedBox(height: 12),
                                  Builder(
                                    builder: (context) {
                                      final errColor = AppColors.dangerFor(isDark);
                                      return Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 10,
                                        ),
                                        margin: const EdgeInsets.only(bottom: 12),
                                        decoration: BoxDecoration(
                                          color: isDark
                                              ? AppColors.dangerSurfaceDark
                                              : AppColors.dangerLight,
                                          borderRadius: BorderRadius.circular(14),
                                          border: Border.all(
                                            color: isDark
                                                ? errColor.withValues(alpha: 0.45)
                                                : AppColors.dangerBorder,
                                          ),
                                        ),
                                        child: Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Padding(
                                              padding:
                                                  const EdgeInsets.only(top: 2),
                                              child: Icon(
                                                Icons.error_outline_rounded,
                                                color: errColor,
                                                size: 18,
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                authState.errorMessage!,
                                                style: TextStyle(
                                                  color: errColor,
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    },
                                  ),
                                ],

                                SizedBox(height: isCompactHeight ? 14 : 18),

                            // ── 3. WHITE CONTAINER CARD FOR INPUTS ────────────
                            Container(
                              decoration: BoxDecoration(
                                color: cardBg,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: cardBorder, width: 1.0),
                                boxShadow: cardShadow,
                              ),
                              padding: EdgeInsets.symmetric(
                                horizontal: isCompactWidth ? 16 : 18,
                                vertical: isCompactHeight ? 14 : 16,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _buildLoginField(
                                    isDark: isDark,
                                    label: 'Email Address',
                                    controller: _emailController,
                                    focusNode: _emailFocusNode,
                                    prefixIcon: Icons.mail_outline_rounded,
                                    hintText: 'Enter email',
                                    labelColor: labelColor,
                                    fieldBg: fieldBg,
                                    iconColor: iconColor,
                                    fieldTextColor: fieldTextColor,
                                    keyboardType: TextInputType.emailAddress,
                                    textInputAction: TextInputAction.next,
                                    validator: (val) {
                                      final text = _emailController.text.trim();
                                      if (text.isEmpty) {
                                        return 'Please enter your email.';
                                      }
                                      if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                                          .hasMatch(text)) {
                                        return 'Please enter a valid email address.';
                                      }
                                      return null;
                                    },
                                  ),
                                  const SizedBox(height: 12),
                                  _buildLoginField(
                                    isDark: isDark,
                                    label: 'Password',
                                    controller: _passwordController,
                                    focusNode: _passwordFocusNode,
                                    prefixIcon: Icons.lock_outline_rounded,
                                    hintText: 'Enter password',
                                    labelColor: labelColor,
                                    fieldBg: fieldBg,
                                    iconColor: iconColor,
                                    fieldTextColor: fieldTextColor,
                                    obscureText: _obscurePassword,
                                    textInputAction: TextInputAction.done,
                                    onSubmitted: (_) => _handleLogin(),
                                    validator: (val) {
                                      final text = _passwordController.text;
                                      if (text.isEmpty) {
                                        return 'Please enter your password.';
                                      }
                                      if (text.length < 6) {
                                        return 'Password must be at least 6 characters.';
                                      }
                                      return null;
                                    },
                                    suffixIcon: IconButton(
                                      icon: Icon(
                                        _obscurePassword
                                            ? Icons.visibility_off_outlined
                                            : Icons.visibility_outlined,
                                        color: _passwordFocusNode.hasFocus
                                            ? AppColors.primaryFor(isDark)
                                            : iconColor,
                                        size: 19,
                                      ),
                                      tooltip: _obscurePassword
                                          ? 'Show password'
                                          : 'Hide password',
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(
                                        minWidth: 48,
                                        minHeight: 48,
                                      ),
                                      splashColor: Colors.transparent,
                                      highlightColor: Colors.transparent,
                                      hoverColor: Colors.transparent,
                                      onPressed: () => setState(
                                        () => _obscurePassword =
                                            !_obscurePassword,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 12),

                                  // Checkbox Row (Remember me & Forgot Password)
                                  SizedBox(
                                    width: double.infinity,
                                    child: Wrap(
                                      alignment: WrapAlignment.spaceBetween,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      spacing: 8,
                                      runSpacing: 6,
                                      children: [
                                        InkWell(
                                          borderRadius: BorderRadius.circular(8),
                                          onTap: () => setState(
                                            () => _rememberMe = !_rememberMe,
                                          ),
                                          child: ConstrainedBox(
                                            constraints: const BoxConstraints(
                                              minHeight: 48,
                                            ),
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 4,
                                                vertical: 6,
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  SizedBox(
                                                    width: 20,
                                                    height: 20,
                                                    child: Checkbox(
                                                      value: _rememberMe,
                                                      activeColor:
                                                          AppColors.primaryFor(
                                                              isDark),
                                                      shape:
                                                          RoundedRectangleBorder(
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(
                                                          5,
                                                        ),
                                                      ),
                                                      materialTapTargetSize:
                                                          MaterialTapTargetSize
                                                              .shrinkWrap,
                                                      onChanged: (val) {
                                                        setState(
                                                          () => _rememberMe =
                                                              val ?? true,
                                                        );
                                                      },
                                                    ),
                                                  ),
                                                  const SizedBox(width: 6),
                                                  Text(
                                                    'Remember me',
                                                    style: TextStyle(
                                                      fontSize: 13,
                                                      fontWeight:
                                                          FontWeight.w500,
                                                      color: isDark
                                                          ? AppColors.slate300
                                                          : AppColors.slate800,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                        Material(
                                          color: Colors.transparent,
                                          child: InkWell(
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            onTap: () =>
                                                _showForgotPasswordSheet(
                                                    context),
                                            child: ConstrainedBox(
                                              constraints: const BoxConstraints(
                                                minHeight: 48,
                                              ),
                                              child: Center(
                                                child: Padding(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 8,
                                                    vertical: 8,
                                                  ),
                                                  child: Text(
                                                    'Forgot Password?',
                                                    style: TextStyle(
                                                      fontSize: 13,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color:
                                                          AppColors.primaryFor(
                                                        isDark,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(height: isCompactHeight ? 14 : 18),

                            // ── 4. PRIMARY SIGN IN AS GUARDIAN BUTTON ────────
                            Semantics(
                              button: true,
                              excludeSemantics: true,
                              enabled: !isLoading,
                              label: 'Sign In as Guardian',
                              child: AnimatedScale(
                                scale: ((MediaQuery.maybeDisableAnimationsOf(
                                                context) !=
                                            true) &&
                                        _isButtonPressed &&
                                        !isLoading)
                                    ? 0.98
                                    : 1.0,
                                duration: (MediaQuery.maybeDisableAnimationsOf(
                                            context) ==
                                        true)
                                    ? Duration.zero
                                    : const Duration(milliseconds: 100),
                                curve: Curves.easeOut,
                                child: Material(
                                  color: AppColors.primaryFor(isDark),
                                  borderRadius: BorderRadius.circular(16),
                                  elevation: isDark ? 0 : 2,
                                  shadowColor: isDark
                                      ? Colors.transparent
                                      : AppColors.primaryFor(isDark)
                                          .withValues(alpha: 0.25),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(16),
                                    onTapDown: isLoading
                                        ? null
                                        : (_) => setState(
                                            () => _isButtonPressed = true),
                                    onTapUp: (_) => setState(
                                        () => _isButtonPressed = false),
                                    onTapCancel: () => setState(
                                        () => _isButtonPressed = false),
                                    onTap: isLoading ? null : _handleLogin,
                                    child: Container(
                                      height: isCompactHeight ? 48 : 52,
                                      alignment: Alignment.center,
                                      child: isLoading
                                          ? SizedBox(
                                              width: 22,
                                              height: 22,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2.5,
                                                valueColor:
                                                    AlwaysStoppedAnimation<
                                                      Color
                                                    >(
                                                  AppColors.onPrimaryFor(
                                                      isDark),
                                                ),
                                              ),
                                            )
                                          : FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Row(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                children: [
                                                  Text(
                                                    'Sign In as Guardian',
                                                    style: TextStyle(
                                                      color: AppColors
                                                          .onPrimaryFor(isDark),
                                                      fontSize: 15.5,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      letterSpacing: 0.3,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Icon(
                                                    Icons
                                                        .arrow_forward_rounded,
                                                    color: AppColors
                                                        .onPrimaryFor(isDark),
                                                    size: 19,
                                                  ),
                                                ],
                                              ),
                                            ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(height: isCompactHeight ? 12 : 16),

                            // ── 5. REGISTRATION LINK ──────────────────────────
                            Center(
                              child: Semantics(
                                button: true,
                                label: "Don't have an account? Register Now",
                                child: Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(10),
                                    onTap: isLoading
                                        ? null
                                        : () {
                                            HapticFeedback.selectionClick();
                                            context.pushReplacement(
                                              '/register',
                                            );
                                          },
                                    child: ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        minWidth: 48,
                                        minHeight: 48,
                                      ),
                                      child: Center(
                                        widthFactor: 1.0,
                                        heightFactor: 1.0,
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 8,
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
                                                      : AppColors.slate700,
                                                ),
                                              ),
                                              Text(
                                                'Register Now',
                                                style: TextStyle(
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: AppColors.primaryFor(
                                                    isDark,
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
                              ),
                            ),
                            SizedBox(height: beforeFooterGap),
                            Text(
                              'Navigate Freely. Live Independently.',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                letterSpacing: 0.2,
                                color: isDark
                                    ? AppColors.slate400
                                    : AppColors.slate500,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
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
}

class _ForgotPasswordSheet extends ConsumerStatefulWidget {
  final String initialEmail;
  final Widget Function(
    BuildContext context, {
    required IconData icon,
    required Color accentColor,
    required String label,
    required String value,
    required String copyValue,
    required String tooltip,
    required String snackMessage,
    required Color subtextColor,
  }) buildContactRow;

  const _ForgotPasswordSheet({
    required this.initialEmail,
    required this.buildContactRow,
  });

  @override
  ConsumerState<_ForgotPasswordSheet> createState() =>
      _ForgotPasswordSheetState();
}

class _ForgotPasswordSheetState extends ConsumerState<_ForgotPasswordSheet> {
  late final TextEditingController _emailCtrl;
  bool _isSending = false;
  String? _statusMessage;
  bool _isError = false;

  @override
  void initState() {
    super.initState();
    _emailCtrl = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    super.dispose();
  }

  Future<void> _sendReset() async {
    final email = _emailCtrl.text.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      setState(() {
        _isError = true;
        _statusMessage = 'Enter a valid guardian email address first.';
      });
      return;
    }

    setState(() {
      _isSending = true;
      _isError = false;
      _statusMessage = null;
    });

    try {
      final sent = await ref
          .read(authControllerProvider.notifier)
          .sendPasswordResetEmail(email);
      if (!mounted) return;
      if (sent) {
        setState(() {
          _isSending = false;
          _isError = false;
          _statusMessage =
              'If a guardian account exists for $email, a password reset link has been sent.';
        });
      } else {
        final err = ref.read(authControllerProvider).errorMessage;
        setState(() {
          _isSending = false;
          _isError = true;
          _statusMessage = err ?? 'Could not send password reset email. Please try again.';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSending = false;
        _isError = true;
        _statusMessage = e.toString().replaceFirst('StateError: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? AppColors.surfaceDark : AppColors.surfaceLight;
    final cardBorder = isDark ? AppColors.cardBorderDark : AppColors.cardBorderLight;
    final textColor = isDark ? AppColors.slate100 : AppColors.slate900;
    final subtextColor = isDark ? AppColors.slate400 : AppColors.slate600;
    final primary = AppColors.primaryFor(isDark);

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 24,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      padding: EdgeInsets.fromLTRB(
        24,
        16,
        24,
        32 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.slate700 : AppColors.slate300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Center(
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: primary.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: primary.withValues(alpha: 0.3),
                      width: 1.5,
                    ),
                  ),
                  child: Icon(
                    Icons.lock_reset_rounded,
                    color: primary,
                    size: 32,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Reset Guardian Password',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Roboto',
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: textColor,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Enter your registered email to receive a password reset link, or reach our caregiver support team below.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.45,
                  color: subtextColor,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Guardian Email Address',
                  prefixIcon: Icon(Icons.email_outlined),
                ),
              ),
              if (_statusMessage != null) ...[
                const SizedBox(height: 10),
                Text(
                  _statusMessage!,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: _isError
                        ? (isDark ? AppColors.danger400 : AppColors.danger)
                        : (isDark ? AppColors.success400 : AppColors.success),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              ElevatedButton(
                onPressed: _isSending ? null : _sendReset,
                style: ElevatedButton.styleFrom(
                  backgroundColor: primary,
                  foregroundColor: AppColors.onPrimaryFor(isDark),
                  minimumSize: const Size(double.infinity, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 0,
                ),
                child: _isSending
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.onPrimaryFor(isDark),
                        ),
                      )
                    : const Text(
                        'Send Password Reset Email',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: isDark ? AppColors.slate900 : AppColors.slate100,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: cardBorder),
                ),
                child: Column(
                  children: [
                    widget.buildContactRow(
                      context,
                      icon: Icons.email_outlined,
                      accentColor: primary,
                      label: 'Caregiver Support Email',
                      value: 'support@drishti.app',
                      copyValue: 'support@drishti.app',
                      tooltip: 'Copy Email',
                      snackMessage: 'Support email copied: support@drishti.app',
                      subtextColor: subtextColor,
                    ),
                    const Divider(height: 20),
                    widget.buildContactRow(
                      context,
                      icon: Icons.phone_in_talk_rounded,
                      accentColor: isDark
                          ? AppColors.success400
                          : AppColors.accentSuccess,
                      label: 'Support & Admin Helpline',
                      value: '+91 1800-345-7484',
                      copyValue: '+9118003457484',
                      tooltip: 'Copy Helpline',
                      snackMessage: 'Support helpline copied: +91 1800-345-7484',
                      subtextColor: subtextColor,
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
}
