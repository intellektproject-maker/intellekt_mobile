import 'package:intellekt_mobile/core/ui/motion.dart';
import 'package:flutter/material.dart';

import '../constants/app_sizes.dart';
import '../constants/colors.dart';

/// ===========================================================
/// INTELLEKT CUSTOM BUTTON
/// ===========================================================
///
/// Reusable Primary Button
///
/// Features:
/// • Loading State
/// • Disabled State
/// • Icon Support
/// • Material 3
/// • Consistent Design
///
/// ===========================================================

class CustomButton extends StatelessWidget {
  final String text;

  final VoidCallback? onPressed;

  final bool isLoading;

  final bool enabled;

  final IconData? icon;

  final Color? backgroundColor;

  final Color? foregroundColor;

  final double? width;

  final double height;

  final double borderRadius;

  const CustomButton({
    super.key,
    required this.text,
    required this.onPressed,
    this.isLoading = false,
    this.enabled = true,
    this.icon,
    this.backgroundColor,
    this.foregroundColor,
    this.width,
    this.height = AppSizes.buttonHeight,
    this.borderRadius = AppSizes.buttonRadius,
  });

  @override
  Widget build(BuildContext context) {
    final active = enabled && !isLoading && onPressed != null;
    final useGradient = backgroundColor == null;
    return Pressable(
      haptic: active,
      pressedScale: active ? 0.97 : 1,
      child: AnimatedContainer(
        duration: AppMotion.medium,
        width: width ?? double.infinity,
        height: height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(borderRadius + 4),
          gradient: useGradient && (active || isLoading)
              ? const LinearGradient(
                  colors: [AppTones.royal, AppColors.primary],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                )
              : null,
          boxShadow: active
              ? [
                  BoxShadow(
                    color: (backgroundColor ?? AppColors.primary)
                        .withValues(alpha: 0.32),
                    blurRadius: 18,
                    offset: const Offset(0, 8),
                  ),
                ]
              : null,
        ),
        child: ElevatedButton(
        onPressed: (!enabled || isLoading)
            ? null
            : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: useGradient
              ? Colors.transparent
              : backgroundColor,
          foregroundColor:
          foregroundColor ?? Colors.white,
          shadowColor: Colors.transparent,
          disabledBackgroundColor: isLoading && useGradient
              ? Colors.transparent
              : Colors.grey.shade400,
          disabledForegroundColor:
          Colors.white70,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius:
            BorderRadius.circular(borderRadius + 4),
          ),
        ),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          child: isLoading
              ? const SizedBox(
            key: ValueKey("loader"),
            height: 22,
            width: 22,
            child: AppLoader(
              strokeWidth: 2.5,
              valueColor:
              AlwaysStoppedAnimation<Color>(
                Colors.white,
              ),
            ),
          )
              : Row(
            key: const ValueKey("button"),
            mainAxisAlignment:
            MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 20),
                const SizedBox(width: 8),
              ],
              Text(
                text,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  letterSpacing: .2,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
    );
  }
}
