import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'christmas_tree.dart';
import 'festive_settings.dart';

/// Animated "Merry Christmas" banner for the home screens.
///
/// Slides in on first show, has a slowly shifting red/green gradient with
/// twinkling stars, and a snowflake button that turns the snowfall on/off.
class FestiveBanner extends StatefulWidget {
  final String? subtitle;

  /// Shown as "Merry Christmas, [name]!" when given.
  final String? name;

  const FestiveBanner({super.key, this.subtitle, this.name});

  /// Days left until 25 December (0 on Christmas Day; counts to next year
  /// after it).
  static int daysToChristmas([DateTime? now]) {
    final today = DateUtils.dateOnly(now ?? DateTime.now());
    var xmas = DateTime(today.year, 12, 25);
    if (today.isAfter(xmas)) xmas = DateTime(today.year + 1, 12, 25);
    return xmas.difference(today).inDays;
  }

  @override
  State<FestiveBanner> createState() => _FestiveBannerState();
}

class _FestiveBannerState extends State<FestiveBanner>
    with TickerProviderStateMixin {
  late final AnimationController _entry = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  )..forward();

  late final AnimationController _glow = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 4),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _entry.dispose();
    _glow.dispose();
    super.dispose();
  }

  String get _greeting {
    final name = widget.name?.trim() ?? '';
    if (name.isEmpty) return 'Merry Christmas!';
    final first = name.split(RegExp(r'\s+')).first;
    final pretty = first.isEmpty
        ? name
        : first[0].toUpperCase() + first.substring(1).toLowerCase();
    return 'Merry Christmas, $pretty!';
  }

  /// How far through 1–25 December we are, for the candy-cane bar.
  double get _seasonProgress {
    final days = FestiveBanner.daysToChristmas();
    return ((24 - days) / 24).clamp(0.05, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    if (!FestiveSettings.inSeason()) return const SizedBox.shrink();
    final curve = CurvedAnimation(parent: _entry, curve: Curves.easeOutBack);
    return FadeTransition(
      opacity: _entry,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, -0.25),
          end: Offset.zero,
        ).animate(curve),
        child: AnimatedBuilder(
          animation: _glow,
          builder: (context, child) {
            final t = _glow.value;
            return Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: LinearGradient(
                  begin: Alignment(-1 + t, -1),
                  end: Alignment(1 + t, 1),
                  colors: [
                    FestiveColors.red,
                    Color(0xFF8E1B1B),
                    FestiveColors.green,
                  ],
                ),
                border: Border.all(color: FestiveColors.gold, width: 1.5),
                boxShadow: [
                  BoxShadow(
                    color: FestiveColors.gold.withValues(
                      alpha: 0.18 + 0.2 * t,
                    ),
                    blurRadius: 14 + 8 * t,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: CustomPaint(painter: _TwinklePainter(t), child: child),
              ),
            );
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
            child: Row(
              children: [
                const ChristmasTree(size: 58),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _greeting,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontFamily: 'MountainsOfChristmas',
                          fontSize: 25,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.3,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        widget.subtitle ?? 'Season\'s greetings from Intellekt',
                        style: const TextStyle(
                          color: Color(0xFFFFF3C4),
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _CountdownChip(days: FestiveBanner.daysToChristmas()),
                      const SizedBox(height: 6),
                      CandyCaneBar(value: _seasonProgress, height: 7),
                    ],
                  ),
                ),
                ValueListenableBuilder<bool>(
                  valueListenable: FestiveSettings.snowEnabled,
                  builder: (context, on, _) => IconButton(
                    tooltip: on ? 'Turn snow off' : 'Turn snow on',
                    onPressed: FestiveSettings.toggleSnow,
                    icon: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 300),
                      transitionBuilder: (c, a) =>
                          RotationTransition(turns: a, child: c),
                      child: Icon(
                        on ? Icons.ac_unit : Icons.ac_unit_outlined,
                        key: ValueKey(on),
                        color: on ? Colors.white : Colors.white54,
                      ),
                    ),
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

class _TwinklePainter extends CustomPainter {
  final double t;

  _TwinklePainter(this.t);

  static const List<Offset> _spots = [
    Offset(0.30, 0.18),
    Offset(0.52, 0.78),
    Offset(0.68, 0.22),
    Offset(0.80, 0.70),
    Offset(0.44, 0.40),
    Offset(0.92, 0.30),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.white;
    for (var i = 0; i < _spots.length; i++) {
      final s = (math.sin((t * 2 + i * 0.37) * math.pi) + 1) / 2;
      paint.color = Colors.white.withValues(alpha: 0.25 + 0.6 * s);
      final c = Offset(_spots[i].dx * size.width, _spots[i].dy * size.height);
      final r = 1.2 + 1.6 * s;
      canvas.drawCircle(c, r, paint);
      final p = Paint()
        ..color = paint.color
        ..strokeWidth = 0.8;
      canvas.drawLine(c - Offset(r * 2.2, 0), c + Offset(r * 2.2, 0), p);
      canvas.drawLine(c - Offset(0, r * 2.2), c + Offset(0, r * 2.2), p);
    }
  }

  @override
  bool shouldRepaint(covariant _TwinklePainter oldDelegate) =>
      oldDelegate.t != t;
}

class _CountdownChip extends StatelessWidget {
  final int days;

  const _CountdownChip({required this.days});

  @override
  Widget build(BuildContext context) {
    final label = days == 0
        ? 'It\'s Christmas Day!'
        : days == 1
        ? '1 day to Christmas'
        : '$days days to Christmas';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: FestiveColors.gold.withValues(alpha: 0.8)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.card_giftcard,
            size: 14,
            color: FestiveColors.gold,
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
