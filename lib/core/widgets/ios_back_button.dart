import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

/// Pops the current route when possible, or safely falls back to [fallbackRoute]
/// so screens opened via deep links or notifications remain escapable on iOS.
void popOrGoDashboard(
  BuildContext context, {
  String fallbackRoute = '/dashboard',
}) {
  HapticFeedback.lightImpact();
  try {
    if (context.canPop()) {
      context.pop();
      return;
    }
  } catch (_) {}
  if (Navigator.of(context).canPop()) {
    Navigator.of(context).pop();
    return;
  }
  try {
    context.go(fallbackRoute);
  } catch (_) {}
}

/// Consistent iOS-safe AppBar back button with haptic feedback and deep-link fallback.
class IosSafeBackButton extends StatelessWidget {
  final String tooltip;
  final String fallbackRoute;
  final Color? color;

  const IosSafeBackButton({
    super.key,
    this.tooltip = 'Back',
    this.fallbackRoute = '/dashboard',
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final platform = Theme.of(context).platform;
    final isApple =
        platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;
    return IconButton(
      style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
      icon: Icon(
        isApple ? Icons.arrow_back_ios_new_rounded : Icons.arrow_back_rounded,
        color: color,
      ),
      tooltip: tooltip,
      onPressed: () => popOrGoDashboard(context, fallbackRoute: fallbackRoute),
    );
  }
}
