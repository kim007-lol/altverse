import 'package:flutter/material.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/services/auth_provider.dart';
import '../../../core/theme/app_theme.dart';

/// Bottom sheet permintaan link reset password dari layar login.
///
/// App hanya meminta pengiriman email reset; penggantian password terjadi di
/// web app lewat link yang dikirim backend, jadi TIDAK ada form password baru
/// di sini. Respons 200 backend selalu seragam (anti-enumeration): sukses
/// berarti "permintaan diterima", bukan "email terdaftar".
class ForgotPasswordSheet extends StatefulWidget {
  const ForgotPasswordSheet({
    super.key,
    required this.authProvider,
    this.initialEmail = '',
  });

  /// Provider layar login, diteruskan eksplisit supaya sheet tidak bergantung
  /// pada posisi Navigator terhadap Provider di tree.
  final AuthProvider authProvider;

  /// Email yang sudah diketik user di layar login (boleh kosong).
  final String initialEmail;

  static Future<void> show(
    BuildContext context, {
    required AuthProvider authProvider,
    String initialEmail = '',
  }) {
    final tokens = AppTheme.tokensOf(context);
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: tokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        side: BorderSide(color: tokens.border, width: tokens.borderWidth),
      ),
      builder: (_) => ForgotPasswordSheet(
        authProvider: authProvider,
        initialEmail: initialEmail,
      ),
    );
  }

  @override
  State<ForgotPasswordSheet> createState() => _ForgotPasswordSheetState();
}

enum _SheetView { form, success, error }

class _ForgotPasswordSheetState extends State<ForgotPasswordSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _emailController;

  _SheetView _view = _SheetView.form;
  bool _submitting = false;
  String _resultMessage = '';

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _submitting = true);
    final result = await widget.authProvider.requestPasswordReset(
      _emailController.text,
    );
    if (!mounted) return;
    setState(() {
      _submitting = false;
      _resultMessage = result.message;
      _view = result.success ? _SheetView.success : _SheetView.error;
    });
  }

  void _backToForm() {
    // Controller tidak dibuang: email yang sudah diketik tetap terisi.
    setState(() => _view = _SheetView.form);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: tokens.textSecondary.withAlpha(80),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 20),
            switch (_view) {
              _SheetView.form => _buildForm(tokens),
              _SheetView.success => _buildSuccess(tokens),
              _SheetView.error => _buildError(tokens),
            },
          ],
        ),
      ),
    );
  }

  // ─── Form ───

  Widget _buildForm(AppThemeTokens tokens) {
    final s = context.strings;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          s.forgotPasswordTitle,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: tokens.displayFamily,
            fontSize: 20,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
            color: tokens.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          s.tr(
            'Enter your account email. We will send a link to create a new password.',
            'Masukkan email akun kamu. Kami akan mengirim link untuk membuat password baru.',
          ),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: AppTheme.bodyFontFamily,
            fontSize: 14,
            color: tokens.textSecondary,
          ),
        ),
        const SizedBox(height: 20),
        Form(
          key: _formKey,
          child: TextFormField(
            controller: _emailController,
            enabled: !_submitting,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _submit(),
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
                  ? tokens.surfaceAlt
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
                borderSide: BorderSide(color: tokens.accent, width: 1.5),
              ),
            ),
            validator: (value) {
              if (value == null || value.trim().isEmpty) {
                return s.tr('Email is required', 'Email wajib diisi');
              }
              return null;
            },
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 48,
          child: ElevatedButton(
            onPressed: _submitting ? null : _submit,
            style: ElevatedButton.styleFrom(
              backgroundColor: tokens.accent,
              foregroundColor: AppTheme.onColor(tokens.accent),
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: _submitting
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
                    s.tr('Send Reset Link', 'Kirim Link Reset'),
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.onColor(tokens.accent),
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildSuccess(AppThemeTokens tokens) {
    final s = context.strings;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.successColor.withAlpha(28),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.mark_email_read_outlined,
              size: 48,
              color: AppTheme.successColor,
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          s.tr('Check your email', 'Cek email kamu'),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: tokens.displayFamily,
            fontSize: 20,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
            color: tokens.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _resultMessage,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: AppTheme.bodyFontFamily,
            fontSize: 14,
            color: tokens.textSecondary,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          s.tr(
            'If the email has not arrived yet, check your spam or promotions folder and wait a few minutes.',
            'Kalau email belum masuk, cek folder spam atau promosi kamu dan tunggu beberapa menit.',
          ),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: AppTheme.bodyFontFamily,
            fontSize: 13,
            color: tokens.textSecondary.withAlpha(180),
          ),
        ),
        const SizedBox(height: 20),
        SizedBox(
          height: 48,
          child: ElevatedButton(
            onPressed: () => Navigator.of(context).pop(),
            style: ElevatedButton.styleFrom(
              backgroundColor: tokens.accent,
              foregroundColor: AppTheme.onColor(tokens.accent),
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              s.close,
              style: TextStyle(
                fontFamily: tokens.displayFamily,
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppTheme.onColor(tokens.accent),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildError(AppThemeTokens tokens) {
    final s = context.strings;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Icon(
            Icons.error_outline_rounded,
            size: 48,
            color: tokens.danger,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          s.tr('Failed to send link', 'Gagal mengirim link'),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: tokens.displayFamily,
            fontSize: 20,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
            color: tokens.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          _resultMessage,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: AppTheme.bodyFontFamily,
            fontSize: 14,
            color: tokens.textSecondary,
          ),
        ),
        const SizedBox(height: 20),
        SizedBox(
          height: 48,
          child: ElevatedButton(
            onPressed: _backToForm,
            style: ElevatedButton.styleFrom(
              backgroundColor: tokens.accent,
              foregroundColor: AppTheme.onColor(tokens.accent),
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              s.retry,
              style: TextStyle(
                fontFamily: tokens.displayFamily,
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppTheme.onColor(tokens.accent),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(
            foregroundColor: tokens.textSecondary,
          ),
          child: Text(
            s.close,
            style: TextStyle(
              fontFamily: AppTheme.bodyFontFamily,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}