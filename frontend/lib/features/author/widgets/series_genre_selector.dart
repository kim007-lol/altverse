import 'package:flutter/material.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';

class SeriesGenreOption {
  const SeriesGenreOption({required this.id, required this.name});

  final int id;
  final String name;

  static SeriesGenreOption? fromJson(dynamic value) {
    if (value is! Map) return null;
    final id = (value['id'] as num?)?.toInt();
    final name = value['name']?.toString().trim() ?? '';
    if (id == null || id <= 0 || name.isEmpty) return null;
    return SeriesGenreOption(id: id, name: name);
  }
}

class SeriesGenreSelector extends StatelessWidget {
  const SeriesGenreSelector({
    super.key,
    required this.genres,
    required this.selectedIds,
    required this.onChanged,
    this.enabled = true,
  });

  final List<SeriesGenreOption> genres;
  final Set<int> selectedIds;
  final ValueChanged<Set<int>> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final s = context.strings;
    if (genres.isEmpty) {
      return Text(
        s.tr(
          'Categories could not be loaded. Check your connection and try again.',
          'Kategori belum dapat dimuat. Periksa koneksi lalu coba lagi.',
        ),
        style: TextStyle(color: tokens.textSecondary, fontSize: 12),
      );
    }
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final genre in genres)
          FilterChip(
            label: Text(genre.name),
            selected: selectedIds.contains(genre.id),
            onSelected: !enabled
                ? null
                : (selected) {
                    final next = {...selectedIds};
                    if (selected) {
                      next.add(genre.id);
                    } else {
                      next.remove(genre.id);
                    }
                    onChanged(next);
                  },
            selectedColor: tokens.accent.withValues(alpha: 0.18),
            checkmarkColor: tokens.accent,
            labelStyle: TextStyle(
              color: tokens.textPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
      ],
    );
  }
}
