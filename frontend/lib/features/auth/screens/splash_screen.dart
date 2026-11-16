import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/services/auth_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/pop_panel.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _fadeAnimation;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeIn),
    );

    _scaleAnimation = Tween<double>(begin: 0.85, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutBack),
    );

    _controller.forward();

    // Beri waktu cukup agar pengguna dapat membaca logo & tagline brand dengan nyaman
    Future.delayed(const Duration(milliseconds: 2800), () => _checkAuth());
  }

  Future<void> _checkAuth() async {
    if (!mounted) return;
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    bool hasSession = false;
    try {
      hasSession = await authProvider
          .checkToken()
          .timeout(const Duration(seconds: 6), onTimeout: () => authProvider.token != null);
    } catch (_) {
      hasSession = authProvider.token != null;
    }

    if (!mounted) return;
    if (hasSession) {
      final role = authProvider.role;
      if (role == 'admin' || role == 'author') {
        context.go('/author-home');
      } else {
        context.go('/home');
      }
    } else {
      final prefs = await SharedPreferences.getInstance();
      final seenOnboarding = prefs.getBool('onboarding_completed') ?? false;
      if (!mounted) return;
      if (!seenOnboarding) {
        context.go('/onboarding');
      } else {
        context.go('/login');
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);

    return Scaffold(
      backgroundColor: tokens.background,
      body: SafeArea(
        child: Stack(
          children: [
            Center(
              child: FadeTransition(
                opacity: _fadeAnimation,
                child: ScaleTransition(
                  scale: _scaleAnimation,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // Logo box dengan aksen coklat brand & hard shadow bersih
                      PopPanel(
                        color: tokens.accent,
                        borderRadius: 24,
                        padding: const EdgeInsets.all(22),
                        shadowOffset: const Offset(4, 4),
                        child: Icon(
                          Icons.auto_stories_rounded,
                          size: 56,
                          color: AppTheme.onColor(tokens.accent),
                        ),
                      ),
                      const SizedBox(height: 24),

                      // Brand title
                      Text(
                        'AU READER',
                        style: AppTheme.fontDisplay(
                          context,
                          fontSize: 34,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.8,
                          color: tokens.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 10),

                      // Tagline Pill
                      PopTag(
                        label: 'Alternate Universe Stories',
                        backgroundColor: tokens.surfaceAlt,
                        textColor: tokens.textPrimary,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        fontSize: 11,
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // Indikator loading halus di bagian bawah
            Positioned(
              bottom: 36,
              left: 0,
              right: 0,
              child: Center(
                child: SizedBox(
                  width: 32,
                  height: 3,
                  child: LinearProgressIndicator(
                    backgroundColor: tokens.border.withAlpha(30),
                    valueColor: AlwaysStoppedAnimation<Color>(tokens.accent),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
