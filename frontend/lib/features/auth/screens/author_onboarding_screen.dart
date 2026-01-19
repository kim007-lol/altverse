import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/routing/classic_playground_route.dart';
import '../../../core/services/auth_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../widgets/registration_consent.dart';

/// Mandatory onboarding for Author profile creation.
/// Shown when a user picks "Author" for the first time or switches to Author without a pen_name.
class AuthorOnboardingScreen extends StatefulWidget {
  const AuthorOnboardingScreen({super.key});

  @override
  State<AuthorOnboardingScreen> createState() => _AuthorOnboardingScreenState();
}

class _AuthorOnboardingScreenState extends State<AuthorOnboardingScreen> {
  final _formKey = GlobalKey<FormState>();
  final _penNameCtrl = TextEditingController();
  final _bioCtrl = TextEditingController();
  bool _isLoading = false;
  bool _acceptedTerms = false;
  String? _errorMsg;

  @override
  void dispose() {
    _penNameCtrl.dispose();
    _bioCtrl.dispose();
    super.dispose();
  }

  Future<void> _createAuthorProfile() async {
    if (!_acceptedTerms || !_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _errorMsg = null;
    });

    final auth = Provider.of<AuthProvider>(context, listen: false);
    final ok = await auth.switchRole(
      role: 'author',
      penName: _penNameCtrl.text.trim(),
      authorBio: _bioCtrl.text.trim().isNotEmpty ? _bioCtrl.text.trim() : null,
    );

    if (mounted) {
      setState(() => _isLoading = false);
      if (ok) {
        context.go(
          returnsToClassicPlayground(GoRouterState.of(context).uri)
              ? classicPlaygroundPath
              : '/author-home',
        );
      } else {
        setState(() {
          _errorMsg = auth.errorMessage ??
              context.strings.tr(
                'Failed to create Author profile.',
                'Gagal membuat profil Author.',
              );
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final onAccent = AppTheme.onColor(tokens.accent);
    final s = context.strings;

    return Scaffold(
      backgroundColor: tokens.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new, size: 20),
          onPressed: () {
            if (Navigator.canPop(context)) {
              Navigator.pop(context);
            } else {
              context.go(keepClassicPlaygroundReturn(
                '/role-choice',
                GoRouterState.of(context).uri,
              ));
            }
          },
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 8),

                // Header
                Center(
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: tokens.surfaceAlt,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: tokens.border,
                        width: tokens.borderWidth,
                      ),
                    ),
                    child: Icon(
                      Icons.edit_document,
                      size: 40,
                      color: tokens.accent,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Center(
                  child: Text(
                    s.tr('Create Author Profile', 'Buat Profil Author'),
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: tokens.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Center(
                  child: Text(
                    s.tr(
                      'Your Pen Name is displayed publicly on all series and search results. Choose a name that represents your work.',
                      'Pen Name akan tampil publik di semua series\ndan hasil pencarian. Pilih nama yang mewakili karyamu.',
                    ),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: tokens.textSecondary,
                      height: 1.5,
                    ),
                  ),
                ),
                const SizedBox(height: 32),

                // Error
                if (_errorMsg != null) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.red.withAlpha(15),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.red.withAlpha(40)),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.error_outline,
                          color: Colors.red,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _errorMsg!,
                            style: const TextStyle(
                              fontSize: 13,
                              color: Colors.red,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                // Pen Name field
                Text(
                  s.tr('Pen Name *', 'Pen Name *'),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: tokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _penNameCtrl,
                  decoration: InputDecoration(
                    hintText: s.tr(
                      'e.g. Studio Aria, Senpai Art, etc.',
                      'Contoh: Kreator Budi, Senpai Art, dll.',
                    ),
                    hintStyle: TextStyle(
                      color: tokens.textSecondary.withAlpha(150),
                      fontSize: 14,
                    ),
                    prefixIcon: Icon(
                      Icons.badge_outlined,
                      color: tokens.accent,
                    ),
                    filled: true,
                    fillColor: tokens.surface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: tokens.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: tokens.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(
                        color: tokens.accent,
                        width: 1.5,
                      ),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) {
                      return s.tr('Pen Name is required.', 'Pen Name wajib diisi.');
                    }
                    if (v.trim().length < 2) {
                      return s.tr('Pen Name must be at least 2 characters.', 'Pen Name minimal 2 karakter.');
                    }
                    if (v.trim().length > 100) {
                      return s.tr('Pen Name must be at most 100 characters.', 'Pen Name maksimal 100 karakter.');
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 20),

                // Bio field
                Text(
                  s.tr('Short Bio (optional)', 'Bio Singkat (opsional)'),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: tokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _bioCtrl,
                  maxLines: 3,
                  decoration: InputDecoration(
                    hintText: s.tr(
                      'Tell readers about yourself as an author...',
                      'Ceritakan tentang dirimu sebagai author...',
                    ),
                    hintStyle: TextStyle(
                      color: tokens.textSecondary.withAlpha(150),
                      fontSize: 14,
                    ),
                    filled: true,
                    fillColor: tokens.surface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: tokens.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: tokens.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(
                        color: tokens.accent,
                        width: 1.5,
                      ),
                    ),
                    contentPadding: const EdgeInsets.all(16),
                  ),
                ),
                const SizedBox(height: 32),

                // Info box
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: tokens.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: tokens.border),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.info_outline,
                        color: tokens.accent,
                        size: 18,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          s.tr(
                            'Your Author profile is separate from your Reader profile. Both can be discovered independently in Explore.',
                            'Profil Author terpisah dari profil Reader Anda. Keduanya bisa dicari secara independen di halaman Discover.',
                          ),
                          style: TextStyle(
                            fontSize: 12,
                            color: tokens.textSecondary,
                            height: 1.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 28),

                // Submit Button
                RegistrationConsent(
                  value: _acceptedTerms,
                  onChanged: (value) => setState(() => _acceptedTerms = value),
                ),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: _isLoading || !_acceptedTerms ? null : _createAuthorProfile,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: tokens.accent,
                      foregroundColor: onAccent,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      elevation: 0,
                    ),
                    child: _isLoading
                        ? SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: onAccent,
                            ),
                          )
                        : Text(
                            s.tr('Create Profile & Continue', 'Buat Profil & Lanjut'),
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: onAccent,
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 40),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
