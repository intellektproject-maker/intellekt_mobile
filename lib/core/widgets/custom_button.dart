import 'package:intellekt_mobile/core/ui/depth.dart';
import 'package:intellekt_mobile/core/ui/motion.dart';
import 'package:intellekt_mobile/core/ui/success_feedback.dart';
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

class CustomButton extends StatefulWidget {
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
  State<CustomButton> createState() => _CustomButtonState();
}

class _CustomButtonState extends State<CustomButton> {
  final GlobalKey<ShakeState> _shake = GlobalKey();
  DateTime? _busyUntil;
  bool _tick = false;

  @override
  void initState() {
    super.initState();
    SaveFeedback.success.addListener(_onSuccess);
    SaveFeedback.failure.addListener(_onFailure);
  }

  @override
  void didUpdateWidget(CustomButton old) {
    super.didUpdateWidget(old);
    if (old.isLoading && !widget.isLoading) {
      _busyUntil = DateTime.now().add(const Duration(seconds: 2));
    }
  }

  bool get _wasBusy =>
      widget.isLoading ||
      (_busyUntil != null && DateTime.now().isBefore(_busyUntil!));

  void _onSuccess() {
    if (!mounted || !_wasBusy) return;
    setState(() => _tick = true);
    Future.delayed(const Duration(milliseconds: 1100), () {
      if (mounted) setState(() => _tick = false);
    });
  }

  void _onFailure() {
    if (!mounted || !_wasBusy) return;
    _shake.currentState?.shake();
  }

  @override
  void dispose() {
    SaveFeedback.success.removeListener(_onSuccess);
    SaveFeedback.failure.removeListener(_onFailure);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final active = w.enabled && !w.isLoading && w.onPressed != null;
    final Widget label = AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      transitionBuilder: (c, a) => ScaleTransition(scale: a, child: FadeTransition(opacity: a, child: c)),
      child: w.isLoading
          ? const SizedBox(
              key: ValueKey("loader"),
              height: 22,
              width: 22,
              child: AppLoader(
                strokeWidth: 2.5,
                valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
              ),
            )
          : _tick
              ? const Icon(Icons.check_circle_rounded, key: ValueKey("tick"), size: 26)
              : Row(
                  key: const ValueKey("button"),
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (w.icon != null) ...[
                      Icon(w.icon, size: 20),
                      const SizedBox(width: 8),
                    ],
                    Flexible(
                      child: Text(
                        w.text,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          letterSpacing: .2,
                          color: w.foregroundColor ?? Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
    );
    return Shake(
      key: _shake,
      child: SizedBox(
        width: w.width ?? double.infinity,
        child: DepthButton(
          onPressed: active ? w.onPressed : null,
          dimWhenDisabled: !w.isLoading,
          height: w.height,
          color: w.backgroundColor ?? (active || w.isLoading ? null : Colors.grey.shade500),
          gradient: w.backgroundColor == null && (active || w.isLoading)
              ? const LinearGradient(
                  colors: [AppTones.royal, AppColors.primary],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                )
              : null,
          borderRadius: BorderRadius.circular(w.borderRadius + 4),
          child: Semantics(
            label: w.isLoading ? '${w.text}, loading' : null,
            child: label,
          ),
        ),
      ),
    );
  }
}
