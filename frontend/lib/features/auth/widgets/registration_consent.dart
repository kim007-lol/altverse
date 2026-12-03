import 'package:flutter/material.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/safe_https_url.dart';

class RegistrationConsent extends StatelessWidget {
  const RegistrationConsent({
    super.key,
    required this.value,
    required this.onChanged,
    this.enabled = true,
    this.errorText,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final bool enabled;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final s = context.strings;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          s.tr('Required consent', 'Persetujuan wajib'),
          style: TextStyle(
            color: tokens.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: value,
          onChanged: enabled ? (checked) => onChanged(checked == true) : null,
          activeColor: tokens.accent,
          checkColor: AppTheme.onColor(tokens.accent),
          side: BorderSide(
            color: errorText == null
                ? tokens.textSecondary
                : Theme.of(context).colorScheme.error,
            width: 1.5,
          ),
          title: Text(
            s.tr(
              'I am at least 13 years old and agree to the AltVerse Terms of Service and EULA.',
              'Saya berusia minimal 13 tahun dan menyetujui syarat layanan serta EULA Altverse.',
            ),
            style: TextStyle(color: tokens.textPrimary),
          ),
        ),
        Semantics(
          liveRegion: true,
          child: Text(
            errorText ??
                (value
                    ? s.tr(
                        'Consent confirmed for this registration.',
                        'Persetujuan sudah dicentang untuk pendaftaran ini.',
                      )
                    : s.tr(
                        'Required to create an account, including with Google.',
                        'Wajib dicentang untuk membuat akun, termasuk dengan Google.',
                      )),
            style: TextStyle(
              fontSize: 12,
              color: errorText == null
                  ? tokens.textSecondary
                  : Theme.of(context).colorScheme.error,
            ),
          ),
        ),
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            TextButton(
              onPressed: () =>
                  safeLaunchHttpsUrl('${ApiConstants.webAppUrl}/terms'),
              child: Text(s.consentTermsLink),
            ),
            TextButton(
              onPressed: () =>
                  safeLaunchHttpsUrl('${ApiConstants.webAppUrl}/eula'),
              child: const Text('EULA'),
            ),
          ],
        ),
      ],
    );
  }
}
