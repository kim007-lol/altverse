import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// Keeps Classic editor controls readable on the editor's dark surfaces.
class ClassicStudioTheme extends StatelessWidget {
  const ClassicStudioTheme({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Theme(
    data: AppTheme.buildTheme(
      preset: AppThemePreset.midnightInk,
      brightness: Brightness.dark,
      accent: const Color(0xFFF59E0B),
    ),
    child: child,
  );
}
