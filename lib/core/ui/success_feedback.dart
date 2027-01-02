import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../constants/colors.dart';
import '../utils/error_info.dart';
import 'depth.dart';
import 'error_notice.dart';
import 'motion.dart';

/// App-wide pulses that fire when a save succeeds or fails. Buttons that
/// were just busy listen to these to show a tick or a gentle shake.
class SaveFeedback {
  SaveFeedback._();
  static final ValueNotifier<int> success = ValueNotifier(0);
  static final ValueNotifier<int> failure = ValueNotifier(0);
}

/// Watches every SnackBar the app shows. When the message reports a
/// successful save ("saved", "submitted", "assigned", ...) a check mark pops
/// in the middle of the screen with a ripple and a haptic tap; that SnackBar
/// itself is unchanged. Errors give a short warning vibration and are always
/// shown as a reason and a solution, whatever text the page sent.
class FeedbackScaffoldMessenger extends ScaffoldMessenger {
  const FeedbackScaffoldMessenger({super.key, required super.child});

  @override
  ScaffoldMessengerState createState() => _FeedbackMessengerState();
}

class _FeedbackMessengerState extends ScaffoldMessengerState {
  static final RegExp _success = RegExp(
    r'\b(success|successful|successfully|saved|submitted|assigned|updated|registered|posted|approved|restored|created|added|deleted|marked)\b',
    caseSensitive: false,
  );
  static final RegExp _failure = RegExp(
    r'\b(fail|failed|error|unable|cannot|could not|invalid|required|please|not|no)\b',
    caseSensitive: false,
  );

  final GlobalKey<_CheckLayerState> _checkKey = GlobalKey();

  @override
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showSnackBar(
    SnackBar snackBar, {
    AnimationStyle? snackBarAnimationStyle,
  }) {
    final text = _textOf(snackBar.content);
    final problem = text != null && ErrorInfo.isProblem(text);
    // A new error must not wait behind older messages.
    if (problem) clearSnackBars();
    final controller = super.showSnackBar(
      problem ? _errorBar(snackBar, ErrorInfo.parse(text)) : snackBar,
      snackBarAnimationStyle: snackBarAnimationStyle,
    );
    if (text != null) {
      if (!problem && _success.hasMatch(text) && !_failure.hasMatch(text)) {
        HapticFeedback.mediumImpact();
        _checkKey.currentState?.play();
        SaveFeedback.success.value++;
      } else if (problem || _failure.hasMatch(text)) {
        HapticFeedback.heavyImpact();
        SaveFeedback.failure.value++;
      }
    }
    return controller;
  }

  /// The same SnackBar in red, with time to read the two lines.
  SnackBar _errorBar(SnackBar bar, ErrorInfo info) => SnackBar(
        key: bar.key,
        content: ErrorLines(info, onDark: true),
        backgroundColor: ErrorNotice.red,
        behavior: SnackBarBehavior.floating,
        duration: bar.duration > _errorTime ? bar.duration : _errorTime,
        action: bar.action,
        onVisible: bar.onVisible,
        showCloseIcon: bar.action == null,
        closeIconColor: Colors.white,
      );

  static const Duration _errorTime = Duration(seconds: 8);

  String? _textOf(Widget w) {
    if (w is Text) return w.data ?? w.textSpan?.toPlainText();
    if (w is RichText) return w.text.toPlainText();
    if (w is Flex) {
      final parts = w.children.map(_textOf).whereType<String>();
      return parts.isEmpty ? null : parts.join(' ');
    }
    if (w is Padding && w.child != null) return _textOf(w.child!);
    if (w is Expanded) return _textOf(w.child);
    if (w is Flexible) return _textOf(w.child);
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        super.build(context),
        Positioned.fill(
          child: IgnorePointer(child: _CheckLayer(key: _checkKey)),
        ),
      ],
    );
  }
}

class _CheckLayer extends StatefulWidget {
  const _CheckLayer({super.key});

  @override
  State<_CheckLayer> createState() => _CheckLayerState();
}

class _CheckLayerState extends State<_CheckLayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );

  int _burst = 0;

  void play() {
    if (!mounted) return;
    setState(() => _burst++);
    _c.forward(from: 0);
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
      builder: (context, _) {
        if (_c.value == 0 || _c.value == 1) return const SizedBox.shrink();
        final t = _c.value;
        // 0-0.3 pop in, 0.3-0.55 draw check, 0.75-1 fade out.
        final pop = AppMotion.bounce.transform((t / 0.3).clamp(0, 1));
        final draw = Curves.easeOut.transform(((t - 0.22) / 0.3).clamp(0, 1));
        final fade = 1 - Curves.easeIn.transform(((t - 0.75) / 0.25).clamp(0, 1));
        final ripple = Curves.easeOut.transform((t / 0.7).clamp(0, 1));
        return Opacity(
          opacity: fade,
          child: Center(
            child: Stack(
              alignment: Alignment.center,
              children: [
                ConfettiBurst(key: ValueKey(_burst), size: 300),
                SizedBox(
                  width: 220,
                  height: 220,
                  child: CustomPaint(
                    painter: _CheckPainter(pop, draw, ripple),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _CheckPainter extends CustomPainter {
  final double pop;
  final double draw;
  final double ripple;
  _CheckPainter(this.pop, this.draw, this.ripple);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    const r = 46.0;

    // Ripple rings.
    for (var i = 0; i < 2; i++) {
      final p = (ripple - i * 0.18).clamp(0.0, 1.0);
      if (p <= 0) continue;
      canvas.drawCircle(
        c,
        r + 60 * p,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3 * (1 - p)
          ..color = AppTones.royal.withValues(alpha: 0.45 * (1 - p)),
      );
    }

    // Sparks.
    for (var i = 0; i < 8; i++) {
      final a = i * math.pi / 4 + 0.3;
      final d = r + 10 + 34 * ripple;
      final o = c + Offset(math.cos(a), math.sin(a)) * d;
      canvas.drawCircle(
        o,
        3.2 * (1 - ripple),
        Paint()..color = (i.isEven ? AppTones.periwinkle : AppColors.accent),
      );
    }

    // Badge.
    canvas.drawCircle(
      c + const Offset(0, 6),
      r * pop,
      Paint()
        ..color = AppColors.primary.withValues(alpha: 0.25)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
    );
    canvas.drawCircle(
      c,
      r * pop,
      Paint()
        ..shader = const LinearGradient(
          colors: [AppTones.royal, AppColors.primary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );

    // Check mark.
    if (draw > 0) {
      final path = Path()
        ..moveTo(c.dx - 19, c.dy + 1)
        ..lineTo(c.dx - 5, c.dy + 15)
        ..lineTo(c.dx + 21, c.dy - 13);
      final metric = path.computeMetrics().first;
      canvas.drawPath(
        metric.extractPath(0, metric.length * draw),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = Colors.white,
      );
    }
  }

  @override
  bool shouldRepaint(_CheckPainter old) =>
      old.pop != pop || old.draw != draw || old.ripple != ripple;
}
