import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/routing/classic_playground_route.dart';
import '../../../core/services/auth_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../shared/widgets/language_selector_sheet.dart';
import '../widgets/auth_banner.dart';
import '../widgets/forgot_password_sheet.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _showAdminPortalNotice = false;

  @override
  void initState() {
    super.initState();
    unawaited(_checkGoogleAuthConfig());
  }

  Future<void> _checkGoogleAuthConfig() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    await authProvider.refreshGoogleAuthConfig();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _goToRoleHome(AuthProvider authProvider) {
    final role = authProvider.role;
    final route = GoRouterState.of(context);
    final target = authProvider.lastGoogleNewAccount
        ? keepClassicPlaygroundReturn('/role-choice', route.uri)
        : returnsToClassicPlayground(route.uri)
        ? classicPlaygroundPath
        : ((role == 'admin' || role == 'author') ? '/author-home' : '/home');
    final current = route.uri.toString();
    if (current != target) {
      context.go(target);
    }
  }

  void _showAuthError(
    AuthProvider authProvider,
    String fallback, {
    SnackBarAction? action,
  }) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(authProvider.errorMessage ?? fallback),
        backgroundColor: AppTheme.errorColor,
        action: action,
      ),
    );
  }

  Future<void> _handleLogin() async {
    if (context.read<AuthProvider>().isLoading) return;
    if (!_formKey.currentState!.validate()) return;

    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final success = await authProvider.login(
      email: _emailController.text.trim(),
      password: _passwordController.text,
    );

    if (!mounted) return;

    if (success) {
      if (_showAdminPortalNotice) {
        setState(() => _showAdminPortalNotice = false);
      }
      _goToRoleHome(authProvider);
    } else {
      final err = authProvider.errorMessage ?? '';
      final isAdminBlock = RegExp(
        r'administrator|web admin',
        caseSensitive: false,
      ).hasMatch(err);
      if (_showAdminPortalNotice != isAdminBlock) {
        setState(() => _showAdminPortalNotice = isAdminBlock);
      }
      _showAuthError(authProvider, context.strings.tr('Sign in failed', 'Gagal masuk'));
    }
  }

  Future<void> _handleGoogleSignIn() async {
    if (context.read<AuthProvider>().isLoading) return;
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final success = await authProvider.googleSignIn(signup: false);

    if (!mounted) return;

    if (success) {
      _goToRoleHome(authProvider);
    } else if (authProvider.errorMessage != null) {
      final router = GoRouter.of(context);
      final target = keepClassicPlaygroundReturn(
        '/register',
        GoRouterState.of(context).uri,
      );
      _showAuthError(
        authProvider,
        context.strings.tr('Google sign-in failed', 'Login Google gagal'),
        action: authProvider.lastGoogleSignupRequired
            ? SnackBarAction(
                label: context.strings.signUpButton,
                textColor: Colors.white,
                onPressed: () => router.go(target),
              )
            : null,
      );
    }
  }

  void _openForgotPasswordSheet() {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    ForgotPasswordSheet.show(
      context,
      authProvider: authProvider,
      initialEmail: _emailController.text.trim(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);
    final isLoading = authProvider.isLoading;
    final tokens = AppTheme.tokensOf(context);
    final s = context.strings;

    return Scaffold(
      backgroundColor: tokens.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Align(
                    alignment: Alignment.centerRight,
                    child: LanguagePillButton(),
                  ),
                  const SizedBox(height: 8),
                  // ─── Clean Illustration Hero Banner ───
                  const ComicAuthBanner(icon: Icons.auto_stories_rounded),
                  TextButton(
                    onPressed: () {
                      authProvider.enterGuestMode();
                      context.go('/home');
                    },
                    child: Text(
                      s.tr(
                        'Try without signing in',
                        'Coba tanpa masuk',
                      ),
                    ),
                  ),

                  // ─── Header Typography ───
                  Text(
                    s.loginWelcomeTitle,
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                      color: tokens.textPrimary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    s.tr(
                      'Continue your reading journey',
                      'Lanjutkan perjalanan membacamu',
                    ),
                    style: TextStyle(
                      fontFamily: AppTheme.bodyFontFamily,
                      fontSize: 14,
                      color: tokens.textSecondary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),

                  // ─── Clean Form (Directly on canvas, no box wrap) ───
                  Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Label Email
                        Text(
                          s.emailLabel,
                          style: TextStyle(
                            fontFamily: AppTheme.bodyFontFamily,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: tokens.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextFormField(
                          controller: _emailController,
                          keyboardType: TextInputType.emailAddress,
                          style: TextStyle(
                            fontFamily: AppTheme.bodyFontFamily,
                            color: tokens.textPrimary,
                            fontSize: 14,
                          ),
                          decoration: InputDecoration(
                            hintText: s.emailHint,
                            hintStyle: TextStyle(
                              color: tokens.textSecondary.withAlpha(140),
                              fontSize: 14,
                            ),
                            filled: true,
                            fillColor: tokens.isDark
                                ? tokens.surface
                                : const Color(0xFFF3F4F6),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(
                                color: tokens.isDark
                                    ? tokens.border
                                    : const Color(0xFFE5E7EB),
                                width: 1,
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(
                                color: tokens.isDark
                                    ? tokens.border
                                    : const Color(0xFFE5E7EB),
                                width: 1,
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(
                                color: tokens.accent,
                                width: 1.5,
                              ),
                            ),
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return s.tr('Email is required', 'Email wajib diisi');
                            }
                            if (!value.contains('@')) {
                              return s.tr('Invalid email format', 'Format email tidak valid');
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 16),

                        // Label Password
                        Text(
                          s.passwordLabel,
                          style: TextStyle(
                            fontFamily: AppTheme.bodyFontFamily,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: tokens.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextFormField(
                          controller: _passwordController,
                          obscureText: _obscurePassword,
                          style: TextStyle(
                            fontFamily: AppTheme.bodyFontFamily,
                            color: tokens.textPrimary,
                            fontSize: 14,
                          ),
                          decoration: InputDecoration(
                            hintText: '••••••••',
                            hintStyle: TextStyle(
                              color: tokens.textSecondary.withAlpha(140),
                              fontSize: 14,
                            ),
                            filled: true,
                            fillColor: tokens.isDark
                                ? tokens.surface
                                : const Color(0xFFF3F4F6),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(
                                color: tokens.isDark
                                    ? tokens.border
                                    : const Color(0xFFE5E7EB),
                                width: 1,
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(
                                color: tokens.isDark
                                    ? tokens.border
                                    : const Color(0xFFE5E7EB),
                                width: 1,
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(
                                color: tokens.accent,
                                width: 1.5,
                              ),
                            ),
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscurePassword
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                                size: 20,
                                color: tokens.textSecondary,
                              ),
                              onPressed: () {
                                setState(
                                  () => _obscurePassword = !_obscurePassword,
                                );
                              },
                            ),
                          ),
                          validator: (value) {
                            if (value == null || value.isEmpty) {
                              return s.tr('Password is required', 'Password wajib diisi');
                            }
                            return null;
                          },
                        ),

                        // Forgot password button
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: isLoading
                                ? null
                                : _openForgotPasswordSheet,
                            style: TextButton.styleFrom(
                              foregroundColor: tokens.accent,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 6,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: Text(
                              s.forgotPasswordQuestion,
                              style: TextStyle(
                                fontFamily: AppTheme.bodyFontFamily,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: tokens.accent,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Primary Login Button
                        SizedBox(
                          height: 48,
                          child: ElevatedButton(
                            onPressed: isLoading ? null : _handleLogin,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: tokens.accent,
                              foregroundColor: AppTheme.onColor(tokens.accent),
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: isLoading
                                ? SizedBox(
                                    height: 20,
                                    width: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        AppTheme.onColor(tokens.accent),
                                      ),
                                    ),
                                  )
                                : Text(
                                    s.signInButton,
                                    style: TextStyle(
                                      fontFamily: tokens.displayFamily,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.onColor(tokens.accent),
                                    ),
                                  ),
                          ),
                        ),

                        if (_showAdminPortalNotice) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: tokens.surfaceSecondary,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: tokens.accent,
                                width: 1.5,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  s.tr(
                                    'Administrator accounts sign in via the Web Admin Portal.',
                                    'Akun administrator masuk melalui Portal Web Admin.',
                                  ),
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: tokens.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                SelectableText(
                                  'https://admin.altverse.web.id/login',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: tokens.accent,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],

                        // Google Auth Button
                        GoogleAuthSection(onPressed: _handleGoogleSignIn),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  // ─── Simple Clean Footer (No pill wrapper) ───
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '${s.noAccountPrompt} ',
                        style: TextStyle(
                          fontFamily: AppTheme.bodyFontFamily,
                          color: tokens.textSecondary,
                          fontSize: 14,
                        ),
                      ),
                      GestureDetector(
                        onTap: () => context.push(
                          keepClassicPlaygroundReturn(
                            '/register',
                            GoRouterState.of(context).uri,
                          ),
                        ),
                        child: Text(
                          s.tr('Register', 'Daftar'),
                          style: TextStyle(
                            fontFamily: tokens.displayFamily,
                            fontWeight: FontWeight.w700,
                            color: tokens.accent,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "── or continue with ──  [Continue with Google]" untuk layar auth.
///
/// Menggunakan OutlinedButton bersih dan rapi dengan logo resmi Google.
class GoogleAuthSection extends StatelessWidget {
  const GoogleAuthSection({
    super.key,
    required this.onPressed,
    this.label,
  });

  final VoidCallback? onPressed;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    if (!authProvider.googleSignInEnabled) return const SizedBox.shrink();

    final tokens = AppTheme.tokensOf(context);
    final s = context.strings;
    final buttonLabel = label ?? s.continueWithGoogle;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: Divider(
                color: tokens.isDark ? tokens.border : const Color(0xFFE5E7EB),
                thickness: 1,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                s.orContinueWith,
                style: TextStyle(
                  fontFamily: AppTheme.bodyFontFamily,
                  fontSize: 12,
                  color: tokens.textSecondary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            Expanded(
              child: Divider(
                color: tokens.isDark ? tokens.border : const Color(0xFFE5E7EB),
                thickness: 1,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: OutlinedButton(
            onPressed: authProvider.isLoading ? null : onPressed,
            style: OutlinedButton.styleFrom(
              backgroundColor: tokens.isDark ? tokens.surface : Colors.white,
              foregroundColor: tokens.textPrimary,
              elevation: 0,
              side: BorderSide(
                color: tokens.isDark ? tokens.border : const Color(0xFFE5E7EB),
                width: 1,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: authProvider.isLoading
                ? SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        tokens.textPrimary,
                      ),
                    ),
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Image.asset(
                        'assets/images/g-logo.png',
                        height: 20,
                        width: 20,
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          buttonLabel,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: tokens.displayFamily,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: tokens.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
        if (authProvider.googleSignInProgress != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Semantics(
              liveRegion: true,
              child: Text(
                authProvider.googleSignInProgress!,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: tokens.textSecondary),
              ),
            ),
          ),
      ],
    );
  }
}
