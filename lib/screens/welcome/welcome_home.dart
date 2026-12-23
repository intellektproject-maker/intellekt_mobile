import 'package:intellekt_mobile/core/ui/depth.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/widgets/custom_button.dart';
import '../../core/constants/colors.dart';
import '../../core/ui/motion.dart';
import 'package:go_router/go_router.dart';

import '../../routes/app_routes.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final PageController _pageController = PageController();

  int _currentPage = 0;

  final List<_OnboardingData> _pages = const [
    _OnboardingData(
      icon: Icons.school_rounded,
      title: 'Premium Coaching Center',
      description:
      'Specialized coaching in Mathematics and Physics for higher secondary students.',
    ),
    _OnboardingData(
      icon: Icons.groups_rounded,
      title: 'About Us',
      description:
      'Intellekt Academy provides concept-oriented coaching focused on clarity, analytical thinking, and academic excellence.',
    ),
    _OnboardingData(
      icon: Icons.flag_rounded,
      title: 'Our Mission',
      description:
      'To inspire students to achieve their highest potential in Mathematics and Physics through innovative teaching, strategic guidance, and personal mentoring.',
    ),
    _OnboardingData(
      icon: Icons.visibility_rounded,
      title: 'Our Vision',
      description:
      'To create a generation of INTELLEKTUALS who lead with logic, creativity, and academic excellence.',
    ),
  ];

  void _nextPage() {
    if (_currentPage < _pages.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOut,
      );
    } else {
      context.go(AppRoutes.login);
    }
  }

  void _skipOnboarding() {
    context.go(AppRoutes.login);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final last = _currentPage == _pages.length - 1;
    return Scaffold(
      backgroundColor: Colors.white,
      body: ParallaxBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const FadeSlideIn(
                      offset: Offset(-20, 0),
                      child: Text(
                        'Intellekt',
                        style: TextStyle(
                          color: AppColors.primary,
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    AnimatedOpacity(
                      opacity: last ? 0 : 1,
                      duration: AppMotion.medium,
                      child: TextButton(
                        onPressed: last ? null : _skipOnboarding,
                        child: const Text('Skip'),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: _pages.length,
                  onPageChanged: (index) => setState(() => _currentPage = index),
                  itemBuilder: (context, index) {
                    final page = _pages[index];
                    return AnimatedBuilder(
                      animation: _pageController,
                      builder: (context, child) {
                        double delta = 0;
                        if (_pageController.hasClients &&
                            _pageController.position.haveDimensions) {
                          delta = (_pageController.page ?? 0) - index;
                        }
                        final fade = (1 - delta.abs()).clamp(0.0, 1.0);
                        return Opacity(
                          opacity: fade,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 28),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Transform.translate(
                                  offset: Offset(delta * 120, 0),
                                  child: _OrbitIllustration(icon: page.icon),
                                ),
                                const SizedBox(height: 44),
                                Transform.translate(
                                  offset: Offset(delta * 60, 0),
                                  child: Text(
                                    page.title,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: AppColors.primary,
                                      fontSize: 30,
                                      height: 1.15,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Transform.translate(
                                  offset: Offset(delta * 30, 0),
                                  child: Text(
                                    page.description,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: AppColors.textSecondary,
                                      fontSize: 16.5,
                                      height: 1.55,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(_pages.length, (index) {
                  final isSelected = index == _currentPage;
                  return AnimatedContainer(
                    duration: AppMotion.medium,
                    curve: AppMotion.emphasized,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: isSelected ? 30 : 9,
                    height: 9,
                    decoration: BoxDecoration(
                      gradient: isSelected
                          ? const LinearGradient(
                              colors: [AppTones.royal, AppColors.primary],
                            )
                          : null,
                      color: isSelected ? null : AppTones.mist,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 30),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 30),
                child: CustomButton(
                  text: last ? 'Get Started' : 'Next',
                  icon: last ? Icons.rocket_launch_rounded : Icons.arrow_forward_rounded,
                  height: 56,
                  onPressed: _nextPage,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Floating icon badge with dots orbiting around it.
class _OrbitIllustration extends StatefulWidget {
  final IconData icon;
  const _OrbitIllustration({required this.icon});

  @override
  State<_OrbitIllustration> createState() => _OrbitIllustrationState();
}

class _OrbitIllustrationState extends State<_OrbitIllustration>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 8),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 240,
      height: 240,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, child) {
          final t = _c.value * 2 * math.pi;
          return Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 230,
                height: 230,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: AppTones.mist, width: 1.5),
                ),
              ),
              for (var i = 0; i < 3; i++)
                Transform.translate(
                  offset: Offset(
                    math.cos(t + i * 2.1) * 115,
                    math.sin(t + i * 2.1) * 115,
                  ),
                  child: Container(
                    width: 14.0 - i * 3,
                    height: 14.0 - i * 3,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: [AppTones.royal, AppColors.accent, AppTones.periwinkle][i],
                    ),
                  ),
                ),
              Transform.translate(
                offset: Offset(0, 8 * math.sin(t * 2)),
                child: child,
              ),
            ],
          );
        },
        child: Container(
          width: 168,
          height: 168,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(48),
            gradient: AppTones.header,
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.35),
                blurRadius: 30,
                offset: const Offset(0, 16),
              ),
            ],
          ),
          child: Icon(widget.icon, size: 84, color: Colors.white),
        ),
      ),
    );
  }
}

class _OnboardingData {
  final IconData icon;
  final String title;
  final String description;

  const _OnboardingData({
    required this.icon,
    required this.title,
    required this.description,
  });
}
