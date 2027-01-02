import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intellekt_mobile/core/ui/depth.dart';
import 'package:flutter/services.dart';

import '../constants/colors.dart';
import '../utils/error_info.dart';
import 'error_notice.dart';

/// ===========================================================
/// INTELLEKT MOTION & VISUAL KIT
/// ===========================================================
///
/// One place for every animation and visual effect in the app, all in the
/// brand's navy palette. Screens use these pieces instead of building their
/// own animations.
/// ===========================================================

class AppMotion {
  AppMotion._();

  static const Duration fast = Duration(milliseconds: 180);
  static const Duration medium = Duration(milliseconds: 320);
  static const Duration slow = Duration(milliseconds: 520);
  static const Duration stagger = Duration(milliseconds: 55);

  static const Curve emphasized = Cubic(0.2, 0.0, 0, 1.0);
  static const Curve decelerate = Curves.easeOutCubic;
  static const Curve bounce = Curves.easeOutBack;
}

/// Brand tones built from the primary navy.
class AppTones {
  AppTones._();

  static const Color navy = AppColors.primary; // 0xFF000153
  static const Color indigo = Color(0xFF1B1F8A);
  static const Color royal = Color(0xFF3540C4);
  static const Color periwinkle = Color(0xFF7C86F0);
  static const Color mist = Color(0xFFCCD4FA);
  static const Color haze = Color(0xFFEEF1FE);

  static const LinearGradient header = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [navy, indigo, royal],
    stops: [0.0, 0.55, 1.0],
  );

  static const LinearGradient soft = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Colors.white, haze],
  );

  static List<BoxShadow> depth([double strength = 1]) => [
        BoxShadow(
          color: navy.withValues(alpha: 0.07 * strength),
          blurRadius: 24,
          offset: const Offset(0, 10),
        ),
        BoxShadow(
          color: navy.withValues(alpha: 0.04 * strength),
          blurRadius: 6,
          offset: const Offset(0, 2),
        ),
      ];
}

/// Shared-axis style page transition: the new page fades in while rising
/// slightly and settling from 96% scale; the old page fades back.
class AppPageTransitionsBuilder extends PageTransitionsBuilder {
  const AppPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final enter = CurvedAnimation(
      parent: animation,
      curve: AppMotion.emphasized,
      reverseCurve: Curves.easeInCubic,
    );
    final exit = CurvedAnimation(
      parent: secondaryAnimation,
      curve: AppMotion.emphasized,
    );
    return FadeTransition(
      opacity: Tween<double>(begin: 1, end: 0.6).animate(exit),
      child: ScaleTransition(
        scale: Tween<double>(begin: 1, end: 0.97).animate(exit),
        child: FadeTransition(
          opacity: enter,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.045),
              end: Offset.zero,
            ).animate(enter),
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.965, end: 1).animate(enter),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Wraps anything tappable: it presses in with a soft spring and gives a
/// light haptic tick. Taps still reach the child's own InkWell/handlers.
class Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double pressedScale;
  final bool haptic;

  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.pressedScale = 0.96,
    this.haptic = true,
  });

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) {
        _set(true);
        if (widget.haptic) HapticFeedback.selectionClick();
      },
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _down ? widget.pressedScale : 1,
          duration: _down ? AppMotion.fast : AppMotion.medium,
          curve: _down ? Curves.easeOut : AppMotion.bounce,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Fades and slides its child in once, after `index × stagger`.
class FadeSlideIn extends StatefulWidget {
  final Widget child;
  final int index;
  final Offset offset;
  final Duration duration;

  const FadeSlideIn({
    super.key,
    required this.child,
    this.index = 0,
    this.offset = const Offset(0, 24),
    this.duration = AppMotion.slow,
  });

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: widget.duration);
  late final Animation<double> _t =
      CurvedAnimation(parent: _c, curve: AppMotion.emphasized);

  @override
  void initState() {
    super.initState();
    final delay = AppMotion.stagger * widget.index.clamp(0, 14);
    Future.delayed(delay, () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _t,
      child: widget.child,
      builder: (context, child) => Opacity(
        opacity: _t.value,
        child: Transform.translate(
          offset: widget.offset * (1 - _t.value),
          child: child,
        ),
      ),
    );
  }
}

/// Gives each child a staggered FadeSlideIn.
List<Widget> staggered(List<Widget> children, {int start = 0}) => [
      for (var i = 0; i < children.length; i++)
        FadeSlideIn(index: start + i, child: children[i]),
    ];

/// Slowly drifting soft colour blobs, for login and header backgrounds.
class AuroraBackground extends StatefulWidget {
  final Widget? child;
  final bool dark;

  const AuroraBackground({super.key, this.child, this.dark = false});

  @override
  State<AuroraBackground> createState() => _AuroraBackgroundState();
}

class _AuroraBackgroundState extends State<AuroraBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 14),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _AuroraPainter(_c, widget.dark),
            ),
          ),
        ),
        if (widget.child != null) widget.child!,
      ],
    );
  }
}

class _AuroraPainter extends CustomPainter {
  final Animation<double> t;
  final bool dark;

  _AuroraPainter(this.t, this.dark) : super(repaint: t);

  @override
  void paint(Canvas canvas, Size size) {
    final a = t.value * 2 * math.pi;
    if (dark) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()..shader = AppTones.header.createShader(Offset.zero & size),
      );
    }
    final blobs = dark
        ? [
            (AppTones.periwinkle, 0.55),
            (AppTones.royal, 0.5),
            (const Color(0xFF5B9DFF), 0.35),
          ]
        : [
            (AppTones.mist, 0.7),
            (AppTones.periwinkle, 0.28),
            (const Color(0xFFB9E3FF), 0.45),
          ];
    final centers = [
      Offset(
        size.width * (0.2 + 0.12 * math.sin(a)),
        size.height * (0.18 + 0.08 * math.cos(a * 1.0)),
      ),
      Offset(
        size.width * (0.85 + 0.1 * math.cos(a)),
        size.height * (0.42 + 0.1 * math.sin(a * 2.0)),
      ),
      Offset(
        size.width * (0.35 + 0.15 * math.cos(a + 1.3)),
        size.height * (0.88 + 0.06 * math.sin(a)),
      ),
    ];
    final r = math.max(size.width, size.height) * 0.42;
    for (var i = 0; i < blobs.length; i++) {
      final (color, alpha) = blobs[i];
      canvas.drawCircle(
        centers[i],
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [
              color.withValues(alpha: alpha),
              color.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: centers[i], radius: r)),
      );
    }
  }

  @override
  bool shouldRepaint(_AuroraPainter old) => old.dark != dark;
}

/// Frosted white card with a hairline border and soft depth.
class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final double opacity;

  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.radius = 24,
    this.opacity = 0.82,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: opacity),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
        boxShadow: AppTones.depth(1.4),
      ),
      child: child,
    );
  }
}

/// Drop-in for CircularProgressIndicator: a rotating navy gradient arc with
/// a soft track. Supports the same commonly used arguments.
class AppLoader extends StatefulWidget {
  final Color? color;
  final Color? backgroundColor;
  final double strokeWidth;
  final double? value;
  final Animation<Color?>? valueColor;

  const AppLoader({
    super.key,
    this.color,
    this.backgroundColor,
    this.strokeWidth = 4,
    this.value,
    this.valueColor,
  });

  @override
  State<AppLoader> createState() => _AppLoaderState();
}

class _AppLoaderState extends State<AppLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void initState() {
    super.initState();
    if (widget.value == null) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.valueColor?.value ??
        widget.color ??
        Theme.of(context).progressIndicatorTheme.color ??
        AppColors.primary;
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _ArcPainter(
            _c,
            color,
            widget.backgroundColor ?? color.withValues(alpha: 0.12),
            widget.strokeWidth,
            widget.value,
          ),
        ),
      ),
    );
  }
}

class _ArcPainter extends CustomPainter {
  final Animation<double> t;
  final Color color;
  final Color track;
  final double stroke;
  final double? value;

  _ArcPainter(this.t, this.color, this.track, this.stroke, this.value)
      : super(repaint: t);

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width, size.height);
    final rect = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: s - stroke,
      height: s - stroke,
    );
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, 2 * math.pi, false, base..color = track);
    if (value != null) {
      canvas.drawArc(rect, -math.pi / 2, 2 * math.pi * value!.clamp(0, 1),
          false, base..color = color);
      return;
    }
    final v = t.value;
    final sweep = math.pi * (0.35 + 0.9 * math.sin(v * math.pi).abs());
    final start = v * 2 * math.pi * 1.5 - math.pi / 2;
    canvas.drawArc(
      rect,
      start,
      sweep,
      false,
      base
        ..shader = SweepGradient(
          startAngle: 0,
          endAngle: 2 * math.pi,
          transform: GradientRotation(start),
          colors: [color.withValues(alpha: 0.15), color],
          stops: [0, sweep / (2 * math.pi)],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_ArcPainter old) =>
      old.color != color || old.value != value;
}

/// Shimmering placeholder block used while content loads.
class Shimmer extends StatefulWidget {
  final Widget child;
  const Shimmer({super.key, required this.child});

  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) => ShaderMask(
        blendMode: BlendMode.srcATop,
        shaderCallback: (rect) => LinearGradient(
          begin: Alignment(-1 - 2 + 4 * _c.value, -0.3),
          end: Alignment(1 - 2 + 4 * _c.value, 0.3),
          colors: const [
            Color(0xFFE9ECF7),
            Color(0xFFF8F9FE),
            Color(0xFFE9ECF7),
          ],
          stops: const [0.35, 0.5, 0.65],
        ).createShader(rect),
        child: child,
      ),
    );
  }
}

class SkeletonBox extends StatelessWidget {
  final double height;
  final double? width;
  final double radius;
  const SkeletonBox({super.key, this.height = 16, this.width, this.radius = 10});

  @override
  Widget build(BuildContext context) => Container(
        height: height,
        width: width,
        decoration: BoxDecoration(
          color: const Color(0xFFE9ECF7),
          borderRadius: BorderRadius.circular(radius),
        ),
      );
}

/// A ready-made list of shimmering card skeletons.
class SkeletonList extends StatelessWidget {
  final int count;
  final EdgeInsetsGeometry padding;
  final bool shrinkWrap;
  const SkeletonList({
    super.key,
    this.count = 5,
    this.padding = const EdgeInsets.all(16),
    this.shrinkWrap = false,
  });

  @override
  Widget build(BuildContext context) {
    return Shimmer(
      child: ListView.separated(
        padding: shrinkWrap ? EdgeInsets.zero : padding,
        shrinkWrap: shrinkWrap,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: count,
        separatorBuilder: (_, __) => const SizedBox(height: 14),
        itemBuilder: (_, i) => Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Row(
            children: [
              SkeletonBox(height: 48, width: 48, radius: 14),
              SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(height: 14),
                    SizedBox(height: 10),
                    SkeletonBox(height: 12, width: 140),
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

/// Animated circular progress ring with the value counting up in the middle.
class ProgressRing extends StatelessWidget {
  final double value; // 0..1
  final double size;
  final double stroke;
  final Color? color;
  final Widget? center;
  final String? label;
  final Color? trackColor;
  final Color? textColor;

  const ProgressRing({
    super.key,
    required this.value,
    this.size = 96,
    this.stroke = 10,
    this.color,
    this.center,
    this.label,
    this.trackColor,
    this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    final c = color ?? AppTones.royal;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.clamp(0, 1).toDouble()),
      duration: const Duration(milliseconds: 1200),
      curve: AppMotion.emphasized,
      builder: (context, v, _) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _RingPainter(v, c, stroke, trackColor, textColor != null),
          child: Center(
            child: center ??
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${(v * 100).round()}%',
                      style: TextStyle(
                        fontSize: size * 0.22,
                        fontWeight: FontWeight.w800,
                        color: textColor ?? AppColors.primary,
                      ),
                    ),
                    if (label != null)
                      Text(
                        label!,
                        style: TextStyle(
                          fontSize: size * 0.1,
                          color: textColor?.withValues(alpha: 0.75) ??
                              AppColors.textSecondary,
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

class _RingPainter extends CustomPainter {
  final double v;
  final Color color;
  final double stroke;
  final Color? track;
  final bool onDark;
  _RingPainter(this.v, this.color, this.stroke, [this.track, this.onDark = false]);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(
      stroke / 2,
      stroke / 2,
      size.width - stroke,
      size.height - stroke,
    );
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, 2 * math.pi, false,
        p..color = track ?? color.withValues(alpha: 0.12));
    if (v <= 0) return;
    // Soft drop shadow under the arc so the ring stands off the card.
    canvas.drawArc(
      rect.shift(const Offset(0, 3)),
      -math.pi / 2,
      2 * math.pi * v,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..color = (onDark ? Colors.black : AppTones.navy).withValues(alpha: 0.22)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawArc(
      rect,
      -math.pi / 2,
      2 * math.pi * v,
      false,
      p
        // The track colour is see-through; the arc must be fully opaque,
        // because the paint's alpha also fades the gradient.
        ..color = const Color(0xFF000000)
        ..shader = SweepGradient(
          transform: const GradientRotation(-math.pi / 2),
          colors: onDark
              ? [AppTones.mist, color, color]
              : [Color.lerp(AppTones.periwinkle, color, 0.5)!, color, AppColors.primary],
          // Spread the colours over the drawn part only, so a short arc
          // is not just the pale start of the gradient.
          stops: [0, (v * 0.6).clamp(0.001, 1.0), v.clamp(0.002, 1.0)],
        ).createShader(rect),
    );
    // Glossy highlight along the inner edge.
    canvas.drawArc(
      rect.deflate(stroke * 0.22),
      -math.pi / 2,
      2 * math.pi * v,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke * 0.22
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: 0.35),
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.v != v || old.color != color;
}

/// Number that counts up to its value.
class CountUp extends StatelessWidget {
  final num value;
  final TextStyle? style;
  final String suffix;
  final int decimals;

  const CountUp(
    this.value, {
    super.key,
    this.style,
    this.suffix = '',
    this.decimals = 0,
  });

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.toDouble()),
      duration: const Duration(milliseconds: 900),
      curve: AppMotion.decelerate,
      builder: (context, v, _) =>
          Text('${v.toStringAsFixed(decimals)}$suffix', style: style),
    );
  }
}

/// Greeting by time of day.
String timeGreeting([DateTime? now]) {
  final h = (now ?? DateTime.now()).hour;
  if (h < 12) return 'Good morning';
  if (h < 17) return 'Good afternoon';
  return 'Good evening';
}

/// Big gradient hero header with aurora glow, greeting, name, role chip and
/// an avatar with a pulsing ring.
class HeroHeader extends StatelessWidget {
  final String name;
  final String role;
  final IconData roleIcon;
  final String? subtitle;
  final List<Widget> chips;

  const HeroHeader({
    super.key,
    required this.name,
    required this.role,
    this.roleIcon = Icons.school_rounded,
    this.subtitle,
    this.chips = const [],
  });

  @override
  Widget build(BuildContext context) {
    final first = name.trim().isEmpty ? '' : name.trim().split(' ').first;
    final initial = first.isEmpty ? '?' : first[0].toUpperCase();
    return TiltCard(
      maxTilt: 0.07,
      haptic: false,
      borderRadius: BorderRadius.circular(28),
      child: ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: AuroraBackground(
        dark: true,
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            boxShadow: AppTones.depth(2),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  FloatAbove(lift: 6, child: _PulseAvatar(initial: initial)),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${timeGreeting()},',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.78),
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _titleCase(name),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            height: 1.15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const _WavingHand(),
                ],
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _HeaderChip(icon: roleIcon, label: role),
                  ...chips,
                ],
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 12),
                Text(
                  subtitle!,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.82),
                    fontSize: 13,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
    );
  }

  static String _titleCase(String s) => s
      .trim()
      .split(RegExp(r'\s+'))
      .map((w) => w.isEmpty
          ? w
          : w.length <= 2
              ? w.toUpperCase()
              : w[0].toUpperCase() + w.substring(1).toLowerCase())
      .join(' ');
}

class HeaderChip extends StatelessWidget {
  final IconData icon;
  final String label;
  const HeaderChip({super.key, required this.icon, required this.label});

  @override
  Widget build(BuildContext context) => _HeaderChip(icon: icon, label: label);
}

class _HeaderChip extends StatelessWidget {
  final IconData icon;
  final String label;
  const _HeaderChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: Colors.white),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _PulseAvatar extends StatefulWidget {
  final String initial;
  const _PulseAvatar({required this.initial});

  @override
  State<_PulseAvatar> createState() => _PulseAvatarState();
}

class _PulseAvatarState extends State<_PulseAvatar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 64,
      height: 64,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, child) => Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 56 + 8 * _c.value,
              height: 56 + 8 * _c.value,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.5 * (1 - _c.value)),
                  width: 2,
                ),
              ),
            ),
            child!,
          ],
        ),
        child: Container(
          width: 54,
          height: 54,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              colors: [Colors.white, AppTones.mist],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Text(
            widget.initial,
            style: const TextStyle(
              color: AppColors.primary,
              fontSize: 24,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }
}

class _WavingHand extends StatefulWidget {
  const _WavingHand();

  @override
  State<_WavingHand> createState() => _WavingHandState();
}

class _WavingHandState extends State<_WavingHand>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 500), () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) => Transform.rotate(
        angle: 0.35 * math.sin(_c.value * math.pi * 4) * (1 - _c.value),
        alignment: Alignment.bottomRight,
        child: child,
      ),
      child: const Text('👋', style: TextStyle(fontSize: 30)),
    );
  }
}

/// A feature tile: gradient icon badge, title, subtitle, press animation
/// and a little arrow that slides on press.
class FeatureTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Color? tint;

  /// Replaces the gradient icon badge (e.g. with a small 3D object).
  final Widget? iconSlot;

  /// Optional builder for a light 3D tile icon. Set once by the 3D engine.
  static Widget? Function(IconData icon, Color tint)? iconBuilder;

  const FeatureTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.tint,
    this.iconSlot,
  });

  @override
  Widget build(BuildContext context) {
    final c = tint ?? AppTones.royal;
    return TiltCard(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppTones.haze, width: 1.2),
          boxShadow: AppTones.depth(),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                FloatAbove(child: iconSlot ?? FeatureTile.iconBuilder?.call(icon, c) ?? Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(15),
                    gradient: LinearGradient(
                      colors: [c, Color.lerp(c, AppColors.primary, 0.55)!],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: c.withValues(alpha: 0.35),
                        blurRadius: 12,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: Icon(icon, color: Colors.white, size: 24),
                )),
                const Spacer(),
                Container(
                  width: 30,
                  height: 30,
                  decoration: const BoxDecoration(
                    color: AppTones.haze,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.arrow_forward_rounded,
                    size: 17,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              title,
              style: const TextStyle(
                color: AppColors.primary,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(
                subtitle!,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12.5,
                  height: 1.3,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Friendly animated empty / error state: floating icon in a soft halo.
class AnimatedEmptyState extends StatefulWidget {
  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  const AnimatedEmptyState({
    super.key,
    this.icon = Icons.inbox_rounded,
    required this.title,
    this.message,
    this.action,
  });

  @override
  State<AnimatedEmptyState> createState() => _AnimatedEmptyStateState();
}

class _AnimatedEmptyStateState extends State<AnimatedEmptyState>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeSlideIn(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedBuilder(
              animation: _c,
              builder: (context, child) => Transform.translate(
                offset: Offset(0, -8 * Curves.easeInOut.transform(_c.value)),
                child: child,
              ),
              child: Container(
                width: 104,
                height: 104,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [AppTones.mist, AppTones.haze],
                  ),
                ),
                child: Icon(widget.icon, size: 48, color: AppTones.royal),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              widget.title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.primary,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (widget.message != null &&
                ErrorInfo.isErrorText(widget.message!)) ...[
              const SizedBox(height: 14),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: ErrorNotice(widget.message!, title: ''),
              ),
            ] else if (widget.message != null) ...[
              const SizedBox(height: 6),
              Text(
                widget.message!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            ],
            if (widget.action != null) ...[
              const SizedBox(height: 16),
              widget.action!,
            ],
          ],
        ),
      ),
    );
  }
}

/// Section heading with an accent bar that grows in.
class SectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const SectionTitle(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: AppMotion.slow,
          curve: AppMotion.emphasized,
          builder: (context, v, _) => Container(
            width: 5,
            height: 22 * v,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(4),
              gradient: const LinearGradient(
                colors: [AppTones.periwinkle, AppColors.primary],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              color: AppColors.primary,
              fontSize: 20,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.2,
            ),
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

/// AppBar that paints the brand gradient when it uses the default navy
/// colour. Any screen that asks for another colour keeps that colour.
class GradientAppBar extends AppBar {
  GradientAppBar({
    super.key,
    super.leading,
    super.automaticallyImplyLeading,
    super.title,
    super.actions,
    super.bottom,
    super.elevation,
    super.scrolledUnderElevation,
    super.shadowColor,
    super.surfaceTintColor,
    super.shape,
    super.backgroundColor,
    super.foregroundColor,
    super.iconTheme,
    super.actionsIconTheme,
    super.centerTitle,
    super.titleSpacing,
    super.toolbarHeight,
    super.titleTextStyle,
    super.systemOverlayStyle,
  }) : super(
          flexibleSpace: (backgroundColor == null ||
                  backgroundColor == AppColors.primary)
              ? const _AppBarGradient()
              : const _AppBarAccent(),
        );
}

/// Light headers get a soft lilac wash and a thin brand-gradient line at the
/// bottom, so they match the gradient headers.
class _AppBarAccent extends StatelessWidget {
  const _AppBarAccent();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white, AppTones.haze],
        ),
      ),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: SizedBox(
          height: 3,
          width: double.infinity,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [AppTones.navy, AppTones.royal, AppTones.periwinkle],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AppBarGradient extends StatelessWidget {
  const _AppBarGradient();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [AppTones.navy, AppTones.indigo, AppTones.royal],
          stops: [0, 0.6, 1],
        ),
      ),
      child: SizedBox.expand(),
    );
  }
}


/// The page body rises in softly when a page opens (about 320 ms).
/// Nothing in it is blocked while it moves.
class PageReveal extends StatefulWidget {
  final Widget child;
  const PageReveal({super.key, required this.child});

  @override
  State<PageReveal> createState() => _PageRevealState();
}

class _PageRevealState extends State<PageReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.status == AnimationStatus.dismissed) {
      if (reduceMotion(context)) {
        _c.value = 1;
      } else {
        _c.forward();
      }
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) {
        final t = Curves.easeOutCubic.transform(_c.value);
        if (t >= 1) return child!;
        return Opacity(
          opacity: t,
          child: Transform.translate(offset: Offset(0, 14 * (1 - t)), child: child),
        );
      },
    );
  }
}


/// A [Card] that rises in softly the first time it is built (also when a list
/// scrolls it into view). Same look and behaviour as [Card] otherwise.
class RevealCard extends Card {
  const RevealCard({
    super.key,
    super.color,
    super.shadowColor,
    super.surfaceTintColor,
    super.elevation,
    super.shape,
    super.borderOnForeground,
    super.margin,
    super.clipBehavior,
    super.child,
    super.semanticContainer,
  });

  @override
  Widget build(BuildContext context) => _Rise(child: super.build(context));
}

class _Rise extends StatefulWidget {
  final Widget child;
  const _Rise({required this.child});

  @override
  State<_Rise> createState() => _RiseState();
}

class _RiseState extends State<_Rise> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.status == AnimationStatus.dismissed) {
      if (reduceMotion(context)) {
        _c.value = 1;
      } else {
        _c.forward();
      }
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) {
        final t = Curves.easeOutCubic.transform(_c.value);
        if (t >= 1) return child!;
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, 18 * (1 - t)),
            child: Transform.scale(scale: 0.97 + 0.03 * t, child: child),
          ),
        );
      },
    );
  }
}


/// Text with a number in it (like "₹12,500" or "84%") whose number counts up
/// from zero when it first shows. The last frame is exactly [text].
class CountUpText extends StatelessWidget {
  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  const CountUpText(this.text, {super.key, this.style, this.maxLines, this.overflow});

  static final _number = RegExp(r'\d[\d,]*(\.\d+)?');

  @override
  Widget build(BuildContext context) {
    final m = _number.firstMatch(text);
    if (m == null || reduceMotion(context)) {
      return Text(text, style: style, maxLines: maxLines, overflow: overflow);
    }
    final raw = m.group(0)!;
    final target = double.tryParse(raw.replaceAll(',', '')) ?? 0;
    final decimals = m.group(1) == null ? 0 : m.group(1)!.length - 1;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 800),
      curve: AppMotion.decelerate,
      builder: (context, t, _) {
        final shown = t >= 1
            ? text
            : text.replaceRange(m.start, m.end, (target * t).toStringAsFixed(decimals));
        return Text(shown, style: style, maxLines: maxLines, overflow: overflow);
      },
    );
  }
}
