import 'package:flutter/material.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/utils/safe_https_url.dart';

class RegistrationConsent extends StatelessWidget {
  const RegistrationConsent({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        value: value,
        onChanged: (checked) => onChanged(checked == true),
        title: const Text('Saya berusia minimal 13 tahun dan menyetujui syarat layanan serta EULA Altverse.'),
      ),
      Wrap(
        alignment: WrapAlignment.center,
        children: [
          TextButton(
            onPressed: () => safeLaunchHttpsUrl('${ApiConstants.webAppUrl}/terms'),
            child: const Text('Syarat layanan'),
          ),
          TextButton(
            onPressed: () => safeLaunchHttpsUrl('${ApiConstants.webAppUrl}/eula'),
            child: const Text('EULA'),
          ),
        ],
      ),
    ],
  );
}
