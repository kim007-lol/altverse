import 'dart:async';

import 'package:flutter/material.dart';
import '../widgets/registration_consent.dart';
import 'package:go_router/go_router.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/routing/classic_playground_route.dart';
import 'package:provider/provider.dart';
import '../../../core/services/auth_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../shared/widgets/language_selector_sheet.dart';
import '../widgets/auth_banner.dart';
import 'login_screen.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _pageController = PageController();
  int _currentStep = 0;
  bool _acceptedTerms = false;
  bool _showConsentError = false;

  String _consentMessage(AppStrings s) => s.tr(
    'Please confirm your age and accept the Terms of Service before creating an account.',
    'Centang persetujuan usia dan syarat layanan sebelum membuat akun.',
  );

  bool _checkConsent() {
    if (_acceptedTerms) return true;
    setState(() => _showConsentError = true);
    return false;
  }

  Widget _buildConsent(int step) {
    final auth = context.watch<AuthProvider>();
    final s = context.strings;
    return RegistrationConsent(
      key: ValueKey('registration-consent-step-$step'),
      value: _acceptedTerms,
      enabled: !auth.isLoading,
      errorText: _showConsentError ? _consentMessage(s) : null,
      onChanged: (value) => setState(() {
        _acceptedTerms = value;
        _showConsentError = false;
      }),
    );
  }

  // Step 1: Basic Data
  final _nameCtrl = TextEditingController();
  final _usernameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _passConfirmCtrl = TextEditingController();

  bool _obscurePass = true;
  bool _obscureConfirm = true;

  // Step 2: Role
  String _selectedRole = 'reader';

  // Author specific
  final _penNameCtrl = TextEditingController();
  final _bioCtrl = TextEditingController();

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
    _nameCtrl.dispose();
    _usernameCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _passConfirmCtrl.dispose();
    _penNameCtrl.dispose();
    _bioCtrl.dispose();
    _pageController.dispose();
    super.dispose();
  }

  void _nextStep() {
    if (context.read<AuthProvider>().isLoading) return;
    final s = context.strings;
    if (_currentStep == 0) {
      if (_nameCtrl.text.trim().isEmpty) {
        _showError(s.tr('Full name is required.', 'Nama lengkap wajib diisi!'));
        return;
      }
      if (_usernameCtrl.text.trim().isEmpty) {
        _showError(s.tr('Username is required.', 'Username wajib diisi!'));
        return;
      }
      if (_emailCtrl.text.trim().isEmpty) {
        _showError(s.tr('Email is required.', 'Email wajib diisi!'));
        return;
      }
      if (!_emailCtrl.text.contains('@')) {
        _showError(s.tr('Invalid email format.', 'Format email tidak valid!'));
        return;
      }
      if (_passCtrl.text.isEmpty) {
        _showError(s.tr('Password is required.', 'Kata sandi wajib diisi!'));
        return;
      }
      if (_passCtrl.text.length < 8) {
        _showError(s.tr('Password must be at least 8 characters.', 'Kata sandi minimal 8 karakter!'));
        return;
      }
      if (_passConfirmCtrl.text.isEmpty) {
        _showError(s.tr('Password confirmation is required.', 'Konfirmasi kata sandi wajib diisi!'));
        return;
      }
      if (_passCtrl.text != _passConfirmCtrl.text) {
        _showError(s.tr('Password and confirmation do not match.', 'Kata sandi dan konfirmasi tidak cocok!'));
        return;
      }
      if (!_checkConsent()) return;

      _pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
      setState(() => _currentStep = 1);
    } else {
      _handleRegister();
    }
  }

  void _previousStep() {
    if (_currentStep == 1) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
      setState(() => _currentStep = 0);
    } else if (context.canPop()) {
      context.pop();
    } else {
      _goToLogin();
    }
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: AppTheme.errorColor),
    );
  }

  Future<void> _handleRegister() async {
    if (context.read<AuthProvider>().isLoading || !_checkConsent()) return;
    final s = context.strings;
    if (_nameCtrl.text.trim().isEmpty ||
        _usernameCtrl.text.trim().isEmpty ||
        _emailCtrl.text.trim().isEmpty ||
        _passCtrl.text.isEmpty) {
      _showError(
        s.tr(
          'Please complete your account details in Step 1 first.',
          'Mohon lengkapi Data Akun di Langkah 1 terlebih dahulu!',
        ),
      );
      _pageController.animateToPage(
        0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
      setState(() => _currentStep = 0);
      return;
    }
    if (_passCtrl.text.length < 8) {
      _showError(s.tr('Password must be at least 8 characters.', 'Kata sandi minimal 8 karakter!'));
      _pageController.animateToPage(
        0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
      setState(() => _currentStep = 0);
      return;
    }
    if (_passCtrl.text != _passConfirmCtrl.text) {
      _showError(s.tr('Password and confirmation do not match.', 'Kata sandi dan konfirmasi tidak cocok!'));
      _pageController.animateToPage(
        0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
      setState(() => _currentStep = 0);
      return;
    }
    if (_selectedRole == 'author' && _penNameCtrl.text.trim().isEmpty) {
      _showError(
        s.tr(
          'Pen Name is required for the Author role.',
          'Nama Pena wajib diisi untuk peran Penulis/Author!',
        ),
      );
      return;
    }

    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final success = await authProvider.register(
      acceptedTerms: _acceptedTerms,
      name: _nameCtrl.text.trim(),
      username: _usernameCtrl.text.trim(),
      email: _emailCtrl.text.trim(),
      password: _passCtrl.text,
      passwordConfirmation: _passConfirmCtrl.text,
      role: _selectedRole,
      penName: _penNameCtrl.text.trim(),
      bio: _bioCtrl.text.trim(),
    );

    if (!mounted) return;
    if (success) {
      _goToRoleHome(authProvider);
    } else {
      _showError(
        authProvider.errorMessage ??
            s.tr('Registration failed.', 'Registrasi gagal.'),
      );
    }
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

  void _goToLogin() => context.go(
    keepClassicPlaygroundReturn('/login', GoRouterState.of(context).uri),
  );

  Future<void> _handleGoogleSignIn() async {
    if (context.read<AuthProvider>().isLoading || !_checkConsent()) return;
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final success = await authProvider.googleSignIn(
      signup: true,
      acceptedTerms: _acceptedTerms,
    );

    if (!mounted) return;
    if (success) {
      _goToRoleHome(authProvider);
    } else if (authProvider.errorMessage != null) {
      _showError(authProvider.errorMessage!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);

    return PopScope(
      canPop: _currentStep == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _currentStep == 1) {
          _previousStep();
        }
      },
      child: Scaffold(
        backgroundColor: tokens.background,
        body: SafeArea(
          child: PageView(
            controller: _pageController,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              _buildStep1BasicData(tokens),
              _buildStep2RoleSelection(tokens),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStep1BasicData(AppThemeTokens tokens) {
    final s = context.strings;
    return Center(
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
              // Clean Illustration Hero Banner
              const ComicAuthBanner(icon: Icons.person_add_rounded),

              Text(
                s.registerTitle,
                style: TextStyle(
                  fontFamily: tokens.displayFamily,
                  fontWeight: FontWeight.w800,
                  fontSize: 26,
                  letterSpacing: -0.5,
                  color: tokens.textPrimary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                s.tr('Join the AltVerse community', 'Bergabung dengan komunitas AltVerse'),
                style: TextStyle(
                  fontFamily: AppTheme.bodyFontFamily,
                  fontSize: 14,
                  color: tokens.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),

              // Form fields directly on screen (NO box wrapper)
              _buildFieldLabel(s.tr('Full Name', 'Nama Lengkap'), tokens),
              _buildInput(
                controller: _nameCtrl,
                hint: s.tr('Your full name', 'Nama lengkap kamu'),
                icon: Icons.person_outline_rounded,
                tokens: tokens,
              ),
              const SizedBox(height: 14),

              _buildFieldLabel(s.usernameLabel, tokens),
              _buildInput(
                controller: _usernameCtrl,
                hint: 'username_au',
                icon: Icons.alternate_email_rounded,
                tokens: tokens,
              ),
              const SizedBox(height: 14),

              _buildFieldLabel(s.emailLabel, tokens),
              _buildInput(
                controller: _emailCtrl,
                hint: s.emailHint,
                icon: Icons.email_outlined,
                keyboardType: TextInputType.emailAddress,
                tokens: tokens,
              ),
              const SizedBox(height: 14),

              _buildFieldLabel(s.passwordLabel, tokens),
              _buildInput(
                controller: _passCtrl,
                hint: '••••••••',
                icon: Icons.lock_outline_rounded,
                obscureText: _obscurePass,
                tokens: tokens,
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscurePass
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 20,
                    color: tokens.textSecondary,
                  ),
                  onPressed: () => setState(() => _obscurePass = !_obscurePass),
                ),
              ),
              const SizedBox(height: 14),

              _buildFieldLabel(s.confirmPasswordLabel, tokens),
              _buildInput(
                controller: _passConfirmCtrl,
                hint: '••••••••',
                icon: Icons.lock_outline_rounded,
                obscureText: _obscureConfirm,
                tokens: tokens,
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscureConfirm
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 20,
                    color: tokens.textSecondary,
                  ),
                  onPressed: () =>
                      setState(() => _obscureConfirm = !_obscureConfirm),
                ),
              ),
              const SizedBox(height: 22),

              _buildConsent(0),
              const SizedBox(height: 12),

              // Primary Continue Button
              SizedBox(
                height: 48,
                child: ElevatedButton(
                  onPressed: _nextStep,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: tokens.accent,
                    foregroundColor: AppTheme.onColor(tokens.accent),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    s.tr('Continue', 'Lanjutkan'),
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.onColor(tokens.accent),
                    ),
                  ),
                ),
              ),

              // Google Auth Button
              GoogleAuthSection(onPressed: _handleGoogleSignIn),

              const SizedBox(height: 24),

              // Simple Clean Link to Login
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '${s.haveAccountPrompt} ',
                    style: TextStyle(
                      fontFamily: AppTheme.bodyFontFamily,
                      fontSize: 14,
                      color: tokens.textSecondary,
                    ),
                  ),
                  GestureDetector(
                    onTap: _goToLogin,
                    child: Text(
                      s.signInButton,
                      style: TextStyle(
                        fontFamily: tokens.displayFamily,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: tokens.accent,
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
    );
  }

  Widget _buildStep2RoleSelection(AppThemeTokens tokens) {
    final authProvider = Provider.of<AuthProvider>(context);
    final s = context.strings;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Clean Illustration Hero Banner
              const ComicAuthBanner(icon: Icons.auto_stories_rounded),

              Text(
                s.tr('Choose Your Role', 'Pilih Peran Kamu'),
                style: TextStyle(
                  fontFamily: tokens.displayFamily,
                  fontWeight: FontWeight.w800,
                  fontSize: 26,
                  letterSpacing: -0.5,
                  color: tokens.textPrimary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                s.tr(
                  'Select how you want to use AltVerse',
                  'Pilih cara kamu ingin menggunakan AltVerse',
                ),
                style: TextStyle(
                  fontFamily: AppTheme.bodyFontFamily,
                  fontSize: 14,
                  color: tokens.textSecondary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),

              // Side-by-side Role Cards
              Row(
                children: [
                  Expanded(
                    child: _buildRoleCard(
                      role: 'reader',
                      title: s.roleReaderTitle,
                      subtitle: s.tr('Read & enjoy AU stories', 'Baca & nikmati cerita AU'),
                      icon: Icons.menu_book_rounded,
                      tokens: tokens,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: _buildRoleCard(
                      role: 'author',
                      title: s.tr('Author', 'Kreator'),
                      subtitle: s.tr('Write & share your AU', 'Tulis & bagikan AU-mu'),
                      icon: Icons.brush_rounded,
                      tokens: tokens,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Clean Role Benefits Box
              Container(
                decoration: BoxDecoration(
                  color: tokens.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: tokens.border, width: 1.2),
                ),
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _selectedRole == 'reader'
                          ? s.tr('As a Reader, you can:', 'Sebagai Pembaca, kamu bisa:')
                          : s.tr('As an Author, you can:', 'Sebagai Kreator, kamu bisa:'),
                      style: TextStyle(
                        fontFamily: tokens.displayFamily,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        color: tokens.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (_selectedRole == 'reader') ...[
                      _buildBulletItem(
                        s.tr('Read unlimited AU stories', 'Baca cerita AU tanpa batas'),
                        tokens,
                      ),
                      _buildBulletItem(
                        s.tr('Follow your favorite authors', 'Ikuti kreator favoritmu'),
                        tokens,
                      ),
                      _buildBulletItem(
                        s.tr('Get personalized recommendations', 'Dapatkan rekomendasi khusus untukmu'),
                        tokens,
                      ),
                      _buildBulletItem(
                        s.tr('Collect achievements & rewards', 'Kumpulkan pencapaian & hadiah'),
                        tokens,
                      ),
                    ] else ...[
                      _buildBulletItem(
                        s.tr('Upload & publish your AU stories', 'Unggah & terbitkan cerita AU-mu'),
                        tokens,
                      ),
                      _buildBulletItem(
                        s.tr('Build your follower base & community', 'Bangun pengikut & komunitas'),
                        tokens,
                      ),
                      _buildBulletItem(
                        s.tr('Track reader analytics & performance', 'Pantau analitik & performa pembaca'),
                        tokens,
                      ),
                      _buildBulletItem(
                        s.tr('Collect achievements & author rewards', 'Kumpulkan pencapaian & hadiah kreator'),
                        tokens,
                      ),
                    ],
                  ],
                ),
              ),

              // Extra Inputs for Author Role
              if (_selectedRole == 'author') ...[
                const SizedBox(height: 18),
                _buildFieldLabel(s.tr('Pen Name *', 'Nama Pena *'), tokens),
                _buildInput(
                  controller: _penNameCtrl,
                  hint: s.tr('Your public creator pen name...', 'Nama pena publik karyamu...'),
                  icon: Icons.badge_outlined,
                  tokens: tokens,
                ),
                const SizedBox(height: 14),

                _buildFieldLabel(s.tr('Short Bio (Optional)', 'Bio Singkat (Opsional)'), tokens),
                TextFormField(
                  controller: _bioCtrl,
                  maxLines: 3,
                  style: TextStyle(
                    fontFamily: AppTheme.bodyFontFamily,
                    color: tokens.textPrimary,
                    fontSize: 14,
                  ),
                  decoration: InputDecoration(
                    hintText: s.tr(
                      'Write a little about your works or AU universe...',
                      'Tuliskan sedikit tentang karya atau dunia AU-mu...',
                    ),
                    hintStyle: TextStyle(
                      color: tokens.textSecondary.withAlpha(140),
                      fontSize: 14,
                    ),
                    filled: true,
                    fillColor: tokens.isDark
                        ? tokens.surface
                        : const Color(0xFFF3F4F6),
                    contentPadding: const EdgeInsets.all(14),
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
                      borderSide: BorderSide(color: tokens.accent, width: 1.5),
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 24),

              _buildConsent(1),
              const SizedBox(height: 12),

              // Dual Action Row: [ Back ] & [ Create Account ]
              Row(
                children: [
                  // Back button
                  Expanded(
                    flex: 1,
                    child: SizedBox(
                      height: 48,
                      child: OutlinedButton(
                        onPressed: _previousStep,
                        style: OutlinedButton.styleFrom(
                          backgroundColor: tokens.isDark
                              ? tokens.surface
                              : const Color(0xFFF3F4F6),
                          foregroundColor: tokens.textPrimary,
                          elevation: 0,
                          side: BorderSide(
                            color: tokens.isDark
                                ? tokens.border
                                : const Color(0xFFE5E7EB),
                            width: 1,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          s.back,
                          style: TextStyle(
                            fontFamily: tokens.displayFamily,
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                            color: tokens.textPrimary,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),

                  // Create Account button
                  Expanded(
                    flex: 2,
                    child: SizedBox(
                      height: 48,
                      child: ElevatedButton(
                        onPressed: authProvider.isLoading
                            ? null
                            : _handleRegister,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: tokens.accent,
                          foregroundColor: AppTheme.onColor(tokens.accent),
                          elevation: 0,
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
                                    AppTheme.onColor(tokens.accent),
                                  ),
                                ),
                              )
                            : Text(
                                s.signUpButton,
                                style: TextStyle(
                                  fontFamily: tokens.displayFamily,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.onColor(tokens.accent),
                                ),
                              ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRoleCard({
    required String role,
    required String title,
    required String subtitle,
    required IconData icon,
    required AppThemeTokens tokens,
  }) {
    final isSelected = _selectedRole == role;

    return GestureDetector(
      onTap: () => setState(() => _selectedRole = role),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        height: 145,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isSelected ? tokens.surfaceAlt : tokens.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? tokens.accent : tokens.border,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Stack(
          children: [
            // Checkmark Badge top right when selected
            if (isSelected)
              Positioned(
                top: 0,
                right: 0,
                child: Icon(
                  Icons.check_circle_rounded,
                  size: 20,
                  color: tokens.accent,
                ),
              ),

            // Center Content
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: isSelected ? tokens.accent : tokens.surfaceAlt,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      icon,
                      size: 22,
                      color: isSelected
                          ? AppTheme.onColor(tokens.accent)
                          : tokens.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    title,
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      color: tokens.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontFamily: AppTheme.bodyFontFamily,
                      fontSize: 11,
                      color: tokens.textSecondary,
                    ),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBulletItem(String text, AppThemeTokens tokens) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 6, right: 10),
            width: 5,
            height: 5,
            decoration: BoxDecoration(
              color: tokens.accent,
              shape: BoxShape.circle,
            ),
          ),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontFamily: AppTheme.bodyFontFamily,
                fontSize: 13,
                color: tokens.textPrimary,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFieldLabel(String label, AppThemeTokens tokens) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: AppTheme.bodyFontFamily,
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: tokens.textPrimary,
        ),
      ),
    );
  }

  Widget _buildInput({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    required AppThemeTokens tokens,
    bool obscureText = false,
    Widget? suffixIcon,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return TextFormField(
      controller: controller,
      obscureText: obscureText,
      keyboardType: keyboardType,
      style: TextStyle(
        fontFamily: AppTheme.bodyFontFamily,
        color: tokens.textPrimary,
        fontSize: 14,
      ),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(
          color: tokens.textSecondary.withAlpha(140),
          fontSize: 14,
        ),
        filled: true,
        fillColor: tokens.isDark ? tokens.surface : const Color(0xFFF3F4F6),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: tokens.isDark ? tokens.border : const Color(0xFFE5E7EB),
            width: 1,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: tokens.isDark ? tokens.border : const Color(0xFFE5E7EB),
            width: 1,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: tokens.accent, width: 1.5),
        ),
        suffixIcon: suffixIcon,
      ),
    );
  }
}
