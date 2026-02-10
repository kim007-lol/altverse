import 'package:flutter/material.dart';
import '../../../core/l10n/app_strings.dart';

class ReaderLoadError extends StatelessWidget {
  const ReaderLoadError({
    super.key,
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          ElevatedButton(onPressed: onRetry, child: Text(context.strings.retry)),
        ],
      ),
    ),
  );
}
