import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import 'app_button.dart';
import 'neumorphic_card.dart';

/// Branded 404 Not Found Screen for unhandled or broken navigation routes
class NotFoundScreen extends StatelessWidget {
  final String? uri;

  const NotFoundScreen({super.key, this.uri});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? AppColors.appBgDark : AppColors.appBgLight,
      appBar: AppBar(
        title: const Text('Page Not Found'),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24.0),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: NeumorphicCard(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        color: AppColors.primaryFor(isDark)
                            .withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: ExcludeSemantics(
                        child: Center(
                          child: Icon(
                            Icons.travel_explore_rounded,
                            size: 38,
                            color: AppColors.primaryFor(isDark),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      '404',
                      style: (isDark
                              ? AppTypography.displayLargeDark
                              : AppTypography.displayLargeLight)
                          .copyWith(
                            fontSize: 48,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -1.0,
                          ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Screen Not Found',
                      style: (isDark
                              ? AppTypography.sectionHeadingDark
                              : AppTypography.sectionHeadingLight)
                          .copyWith(fontSize: 20),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'The route you requested could not be found or may have been relocated.',
                      textAlign: TextAlign.center,
                      style: isDark
                          ? AppTypography.bodyMediumDark
                          : AppTypography.bodyMediumLight,
                    ),
                    if (uri != null && uri!.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Builder(
                        builder: (_) {
                          final parsedPath = Uri.tryParse(uri!)?.path;
                          final sanitizedPath =
                              (parsedPath != null && parsedPath.isNotEmpty)
                              ? parsedPath
                              : uri!.split('?').first.split('#').first;
                          if (sanitizedPath.isEmpty) {
                            return const SizedBox.shrink();
                          }
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? AppColors.surfaceInsetDark
                                  : AppColors.surfaceInsetLight,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              sanitizedPath,
                              style: TextStyle(
                                fontSize: 12,
                                fontFamily: 'monospace',
                                color: isDark
                                    ? AppColors.textTertiaryDark
                                    : AppColors.textTertiaryLight,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        },
                      ),
                    ],
                    const SizedBox(height: 24),
                    AppButton(
                      label: 'Return to Main Menu',
                      icon: Icons.home_rounded,
                      onPressed: () {
                        if (GoRouter.maybeOf(context) != null) {
                          context.go('/dashboard');
                        } else {
                          Navigator.of(context).maybePop();
                        }
                      },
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
