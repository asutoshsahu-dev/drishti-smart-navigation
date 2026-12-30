import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';

/// Restrained tonal loading placeholder that respects reduced-motion preferences.
class LoadingSkeleton extends StatefulWidget {
  final double width;
  final double height;
  final double borderRadius;

  const LoadingSkeleton({
    super.key,
    required this.width,
    required this.height,
    this.borderRadius = 6,
  });

  @override
  State<LoadingSkeleton> createState() => _LoadingSkeletonState();
}

class _LoadingSkeletonState extends State<LoadingSkeleton>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    _animation = Tween<double>(
      begin: 0.0,
      end: 0.45,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (disableAnimations) {
      if (_controller.isAnimating) {
        _controller.stop();
      }
      _controller.value = 0.0;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseColor = isDark
        ? AppColors.surfaceInsetDark
        : AppColors.surfaceInsetLight;
    final pulseColor = isDark
        ? AppColors.surfaceDark
        : AppColors.slate200;
    final borderColor = isDark
        ? AppColors.cardBorderDark
        : AppColors.cardBorderLight;

    return Semantics(
      label: 'Loading content...',
      excludeSemantics: true,
      child: AnimatedBuilder(
        animation: _animation,
        builder: (context, child) {
          return Container(
            width: widget.width,
            height: widget.height,
            decoration: BoxDecoration(
              color: Color.lerp(baseColor, pulseColor, _animation.value),
              borderRadius: BorderRadius.circular(widget.borderRadius),
              border: Border.all(
                color: borderColor.withValues(alpha: 0.6),
                width: 1.0,
              ),
            ),
          );
        },
      ),
    );
  }
}
