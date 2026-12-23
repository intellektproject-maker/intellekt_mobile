import 'package:intellekt_mobile/core/ui/three_d/widgets.dart';
import 'package:intellekt_mobile/core/ui/depth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_sizes.dart';
import '../../core/constants/colors.dart';
import '../../core/ui/login_welcome.dart';
import '../../core/ui/motion.dart';
import '../../core/widgets/custom_button.dart';
import '../../core/widgets/custom_textfield.dart';
import '../../core/widgets/intellekt_wordmark.dart';
import '../../providers/auth_provider.dart';
import '../../routes/app_routes.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _loginButtonKey = GlobalKey();

  final TextEditingController _idController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  @override
  void dispose() {
    _idController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final authProvider = context.read<AuthProvider>();

    // Read the button centre now: the page may be gone after the await.
    final buttonBox =
        _loginButtonKey.currentContext?.findRenderObject() as RenderBox?;
    final buttonCentre = buttonBox != null && buttonBox.hasSize
        ? buttonBox.localToGlobal(buttonBox.size.center(Offset.zero))
        : null;

    final success = await authProvider.login(
      id: _idController.text.trim(),
      password: _passwordController.text.trim(),
    );

    if (success) {
      LoginWelcome.play(authProvider.user?.name, buttonCentre);
    }

    if (!mounted) return;

    if (!success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            authProvider.error ?? 'Invalid ID or Password',
          ),
        ),
      );
      return;
    }

    final user = authProvider.user!;

    if (user.mustResetPassword) {
      context.go(AppRoutes.changePassword);
      return;
    }

    if (user.isFaculty || user.isAdmin) {
      context.go(AppRoutes.facultyProfile);
      return;
    }

    if (user.isStudent) {
      context.go('${AppRoutes.studentDashboard}?roll=${user.id}');
      return;
    }

    await authProvider.logout();

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('This account type is not supported by this app.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final loading = context.watch<AuthProvider>().isLoading;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: ParallaxBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSizes.paddingLarge),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Form(
                  key: _formKey,
                  child: Column(
                    children: [
                      const FadeSlideIn(
                        offset: Offset(0, -18),
                        child: Object3D(Object3DKind.logo, size: 180, semanticLabel: 'Intellekt logo'),
                      ),
                      FadeSlideIn(
                        index: 1,
                        offset: const Offset(0, -18),
                        child: const _FloatingMark(),
                      ),
                      const SizedBox(height: 10),
                      const FadeSlideIn(
                        index: 1,
                        child: Text(
                          'Student / Faculty Login',
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 15,
                            letterSpacing: 0.3,
                          ),
                        ),
                      ),
                      const SizedBox(height: 30),
                      FadeSlideIn(
                        index: 2,
                        offset: const Offset(0, 40),
                        child: GlassCard(
                          padding: const EdgeInsets.fromLTRB(22, 26, 22, 24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Row(
                                children: [
                                  Text(
                                    'Welcome back',
                                    style: TextStyle(
                                      color: AppColors.primary,
                                      fontSize: 24,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  SizedBox(width: 8),
                                  Text('👋', style: TextStyle(fontSize: 22)),
                                ],
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'Sign in to continue your learning journey',
                                style: TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 13.5,
                                ),
                              ),
                              const SizedBox(height: 24),
                              FadeSlideIn(
                                index: 4,
                                child: CustomTextField(
                                  controller: _idController,
                                  label: 'User ID',
                                  hint: 'User ID',
                                  prefixIcon: Icons.badge_outlined,
                                  textInputAction: TextInputAction.next,
                                  validator: (value) {
                                    if (value == null || value.trim().isEmpty) {
                                      return 'Enter User ID';
                                    }
                                    return null;
                                  },
                                ),
                              ),
                              const SizedBox(height: 18),
                              FadeSlideIn(
                                index: 5,
                                child: CustomTextField(
                                  controller: _passwordController,
                                  label: 'Password',
                                  hint: 'Enter Password',
                                  prefixIcon: Icons.lock_outline_rounded,
                                  obscureText: true,
                                  onFieldSubmitted: (_) => _login(),
                                  validator: (value) {
                                    if (value == null || value.isEmpty) {
                                      return 'Enter Password';
                                    }
                                    return null;
                                  },
                                ),
                              ),
                              const SizedBox(height: 26),
                              FadeSlideIn(
                                index: 6,
                                child: CustomButton(
                                  key: _loginButtonKey,
                                  text: 'LOGIN',
                                  icon: Icons.arrow_forward_rounded,
                                  isLoading: loading,
                                  onPressed: _login,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 28),
                      FadeSlideIn(
                        index: 8,
                        child: Column(
                          children: [
                            FutureBuilder<PackageInfo>(
                              future: PackageInfo.fromPlatform(),
                              builder: (context, snapshot) => Text(
                                snapshot.hasData
                                    ? 'Version ${snapshot.data!.version}'
                                    : '',
                                style: const TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              '© INTELLEKT',
                              style: TextStyle(color: AppColors.textHint),
                            ),
                          ],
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
    );
  }
}

/// The wordmark gently floating, with a soft glow under it.
class _FloatingMark extends StatefulWidget {
  const _FloatingMark();

  @override
  State<_FloatingMark> createState() => _FloatingMarkState();
}

class _FloatingMarkState extends State<_FloatingMark>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2800),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) => Transform.translate(
        offset: Offset(0, -6 * Curves.easeInOut.transform(_c.value)),
        child: child,
      ),
      child: const IntellektWordmark(fontSize: 42),
    );
  }
}
