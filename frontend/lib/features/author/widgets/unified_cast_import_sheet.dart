import 'package:flutter/material.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/services/api_service.dart';
import '../../../core/theme/app_theme.dart';

class UnifiedCastImportResult {
  const UnifiedCastImportResult({
    required this.importedCount,
    required this.skippedCount,
    required this.characters,
  });

  final int importedCount;
  final int skippedCount;
  final List<Map<String, dynamic>> characters;
}

class UnifiedCastImportSheet extends StatefulWidget {
  const UnifiedCastImportSheet({
    super.key,
    required this.seriesId,
    required this.targetMode,
    this.isObsidianDark = false,
    this.existingModernCharacters = const [],
    this.currentCastToSave = const [],
    this.loadSources,
    this.loadUniverseCharacters,
    this.performImport,
    this.saveCharacterToUniverse,
  });

  final int seriesId;
  /// `'classic'` or `'modern'`
  final String targetMode;
  final bool isObsidianDark;
  final List<Map<String, dynamic>> existingModernCharacters;
  final List<Map<String, dynamic>> currentCastToSave;

  /// Optional test overrides. When null, live [ApiService] endpoints are used.
  final Future<ApiResponse> Function()? loadSources;
  final Future<ApiResponse> Function(int universeId)? loadUniverseCharacters;
  final Future<ApiResponse> Function({
    required String sourceType,
    required int sourceId,
    List<String>? charKeys,
  })? performImport;
  final Future<ApiResponse> Function(
    int universeId,
    Map<String, dynamic> character,
  )? saveCharacterToUniverse;

  static Future<UnifiedCastImportResult?> show(
    BuildContext context, {
    required int seriesId,
    required String targetMode,
    bool isObsidianDark = false,
    List<Map<String, dynamic>> existingModernCharacters = const [],
    List<Map<String, dynamic>> currentCastToSave = const [],
  }) {
    final bg = isObsidianDark
        ? const Color(0xFF141720)
        : AppTheme.tokensOf(context).surface;
    return showModalBottomSheet<UnifiedCastImportResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => UnifiedCastImportSheet(
        seriesId: seriesId,
        targetMode: targetMode,
        isObsidianDark: isObsidianDark,
        existingModernCharacters: existingModernCharacters,
        currentCastToSave: currentCastToSave,
      ),
    );
  }

  @override
  State<UnifiedCastImportSheet> createState() => _UnifiedCastImportSheetState();
}

class _UnifiedCastImportSheetState extends State<UnifiedCastImportSheet> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _universes = const [];
  List<Map<String, dynamic>> _series = const [];

  String _sourceType = 'universe'; // 'universe' | 'series'
  int? _selectedSourceId;
  bool _loadingUniverseChars = false;
  List<Map<String, dynamic>> _universeChars = const [];
  final Set<String> _selectedCharKeys = <String>{};

  bool _importing = false;
  bool _savingToUniverse = false;
  int? _saveTargetUniverseId;
  String? _actionMessage;

  @override
  void initState() {
    super.initState();
    _fetchSources();
  }

  Future<void> _fetchSources() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = widget.loadSources != null
          ? await widget.loadSources!()
          : await ApiService.getCastSources(forceRefresh: true);
      if (!mounted) return;
      if (!res.success || res.payload is! Map) {
        setState(() {
          _loading = false;
          _error = res.message.isNotEmpty
              ? res.message
              : AppStrings.current.tr(
                  'Unable to load cast sources. Please try again.',
                  'Sumber tokoh belum berhasil dimuat. Coba lagi.',
                );
        });
        return;
      }
      final payload = (res.payload as Map).cast<String, dynamic>();
      final universes = ((payload['universes'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      final series = ((payload['series'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .where((e) => (e['id'] as num?)?.toInt() != widget.seriesId)
          .toList();

      String nextType = _sourceType;
      int? nextId = _selectedSourceId;
      if (universes.isNotEmpty) {
        nextType = 'universe';
        nextId = (universes.first['id'] as num?)?.toInt();
      } else if (series.isNotEmpty) {
        nextType = 'series';
        nextId = (series.first['id'] as num?)?.toInt();
      } else {
        nextId = null;
      }

      setState(() {
        _universes = universes;
        _series = series;
        _sourceType = nextType;
        _selectedSourceId = nextId;
        _saveTargetUniverseId = universes.isNotEmpty
            ? (universes.first['id'] as num?)?.toInt()
            : null;
        _loading = false;
      });
      if (nextType == 'universe' && nextId != null) {
        await _fetchUniverseCharacters(nextId);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = AppStrings.current.tr(
            'Unable to load cast sources. Check your connection.',
            'Sumber tokoh gagal dimuat. Periksa koneksi kamu.',
          );
        });
      }
    }
  }

  Future<void> _fetchUniverseCharacters(int universeId) async {
    setState(() {
      _loadingUniverseChars = true;
      _universeChars = const [];
      _selectedCharKeys.clear();
    });
    try {
      final res = widget.loadUniverseCharacters != null
          ? await widget.loadUniverseCharacters!(universeId)
          : await ApiService.listUniverseCharacters(universeId);
      if (!mounted) return;
      if (res.success && res.payload is Map) {
        final raw = ((res.payload as Map)['characters'] as List?) ?? const [];
        final list = raw
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        setState(() {
          _universeChars = list;
          _selectedCharKeys
            ..clear()
            ..addAll(
              list
                  .map((c) => (c['char_key'] ?? '').toString().trim())
                  .where((k) => k.isNotEmpty),
            );
          _loadingUniverseChars = false;
        });
      } else {
        setState(() => _loadingUniverseChars = false);
      }
    } catch (_) {
      if (mounted) setState(() => _loadingUniverseChars = false);
    }
  }

  Future<void> _runImport() async {
    final sourceId = _selectedSourceId;
    if (sourceId == null || _importing) return;
    final selectedKeys = _sourceType == 'universe' && _universeChars.isNotEmpty
        ? _selectedCharKeys.toList()
        : null;
    if (_sourceType == 'universe' &&
        _universeChars.isNotEmpty &&
        (selectedKeys == null || selectedKeys.isEmpty)) {
      setState(() {
        _actionMessage = AppStrings.current.tr(
          'Select at least one character to import.',
          'Pilih minimal satu tokoh untuk diimpor.',
        );
      });
      return;
    }

    setState(() {
      _importing = true;
      _actionMessage = null;
    });

    try {
      final ApiResponse res;
      if (widget.performImport != null) {
        res = await widget.performImport!(
          sourceType: _sourceType,
          sourceId: sourceId,
          charKeys: selectedKeys,
        );
      } else if (widget.targetMode == 'modern') {
        res = await ApiService.importModernCharacters(
          widget.seriesId,
          sourceType: _sourceType,
          sourceId: sourceId,
          existingCharacters: widget.existingModernCharacters,
          charKeys: selectedKeys,
        );
      } else {
        res = await ApiService.importClassicCharacters(
          widget.seriesId,
          sourceType: _sourceType,
          sourceId: sourceId,
          charKeys: selectedKeys,
        );
      }
      if (!mounted) return;
      if (!res.success || res.payload is! Map) {
        setState(() {
          _importing = false;
          _actionMessage = res.message.isNotEmpty
              ? res.message
              : AppStrings.current.tr(
                  'Failed to import characters.',
                  'Gagal mengimpor tokoh.',
                );
        });
        return;
      }
      final payload = (res.payload as Map).cast<String, dynamic>();
      final importedCount = (payload['imported_count'] as num?)?.toInt() ?? 0;
      final skippedCount = (payload['skipped_count'] as num?)?.toInt() ?? 0;
      final chars = ((payload['characters'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      Navigator.of(context).pop(
        UnifiedCastImportResult(
          importedCount: importedCount,
          skippedCount: skippedCount,
          characters: chars,
        ),
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _importing = false;
          _actionMessage = AppStrings.current.tr(
            'Import failed due to a connection error.',
            'Impor gagal karena gangguan koneksi.',
          );
        });
      }
    }
  }

  Future<void> _saveCurrentCastToUniverse() async {
    final targetId = _saveTargetUniverseId;
    if (targetId == null ||
        widget.currentCastToSave.isEmpty ||
        _savingToUniverse) {
      return;
    }
    setState(() {
      _savingToUniverse = true;
      _actionMessage = null;
    });
    var saved = 0;
    try {
      for (final ch in widget.currentCastToSave) {
        final res = widget.saveCharacterToUniverse != null
            ? await widget.saveCharacterToUniverse!(targetId, ch)
            : await ApiService.upsertUniverseCharacter(targetId, ch);
        if (res.success) saved++;
      }
      if (!mounted) return;
      setState(() {
        _savingToUniverse = false;
        _actionMessage = AppStrings.current.tr(
          '$saved character(s) saved to Universe.',
          '$saved tokoh berhasil disimpan ke Universe.',
        );
      });
      await _fetchSources();
    } catch (_) {
      if (mounted) {
        setState(() {
          _savingToUniverse = false;
          _actionMessage = AppStrings.current.tr(
            'Could not save characters to Universe.',
            'Gagal menyimpan tokoh ke Universe.',
          );
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final tokens = AppTheme.tokensOf(context);
    final isDark = widget.isObsidianDark;

    final surfaceColor = isDark ? const Color(0xFF141720) : tokens.surface;
    final cardColor =
        isDark ? const Color(0xFF1A1E2A) : tokens.surfaceSecondary;
    final accentColor = isDark ? const Color(0xFFD97706) : tokens.accent;
    final primaryText = isDark ? Colors.white : tokens.textPrimary;
    final secondaryText = isDark ? Colors.white70 : tokens.textSecondary;
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.12)
        : tokens.border.withValues(alpha: 0.45);

    final hasAnySources = _universes.isNotEmpty || _series.isNotEmpty;
    final activeList = _sourceType == 'universe' ? _universes : _series;

    return Container(
      color: surfaceColor,
      padding: EdgeInsets.fromLTRB(
        16,
        14,
        16,
        MediaQuery.viewInsetsOf(context).bottom + 18,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.group_add_rounded, color: accentColor, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    s.tr(
                      'Import Cast from Universe / Series',
                      'Ambil Tokoh dari Universe / Seri Lain',
                    ),
                    style: TextStyle(
                      color: primaryText,
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: s.close,
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(Icons.close_rounded, color: secondaryText),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              s.tr(
                'Safe additive import: existing characters in this series are never deleted.',
                'Impor aman: tokoh yang sudah ada di seri ini tidak pernah dihapus.',
              ),
              style: TextStyle(color: secondaryText, fontSize: 12.5, height: 1.35),
            ),
            const SizedBox(height: 14),
            if (_loading)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 28),
                child: Column(
                  children: [
                    CircularProgressIndicator(color: accentColor),
                    const SizedBox(height: 10),
                    Text(
                      s.tr(
                        'Loading available Universes and series...',
                        'Memuat daftar Universe dan seri...',
                      ),
                      style: TextStyle(color: secondaryText, fontSize: 12.5),
                    ),
                  ],
                ),
              )
            else if (_error != null)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: cardColor,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: borderColor),
                ),
                child: Column(
                  children: [
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: primaryText, fontSize: 13),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: accentColor,
                        side: BorderSide(color: accentColor),
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: _fetchSources,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: Text(s.retry),
                    ),
                  ],
                ),
              )
            else if (!hasAnySources)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cardColor,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: borderColor),
                ),
                child: Column(
                  children: [
                    Icon(Icons.public_rounded, color: secondaryText, size: 32),
                    const SizedBox(height: 8),
                    Text(
                      s.tr(
                        'No other Universe or series cast available yet.',
                        'Belum ada Universe atau seri lain yang memiliki tokoh.',
                      ),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: primaryText,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      s.tr(
                        'Create a Universe in My Series or add characters to another series first.',
                        'Buat Universe di halaman Karya Saya atau tambahkan tokoh di seri lain terlebih dahulu.',
                      ),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: secondaryText, fontSize: 12),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(s.close),
                    ),
                  ],
                ),
              )
            else ...[
              // Source type toggle
              SizedBox(
                height: 48,
                child: SegmentedButton<String>(
                  segments: [
                    ButtonSegment(
                      value: 'universe',
                      icon: const Icon(Icons.public_rounded, size: 16),
                      label: Text(
                        'Universe (${_universes.length})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    ButtonSegment(
                      value: 'series',
                      icon: const Icon(Icons.menu_book_rounded, size: 16),
                      label: Text(
                        s.tr(
                          'Series (${_series.length})',
                          'Seri Lain (${_series.length})',
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                  selected: {_sourceType},
                  onSelectionChanged: (sel) {
                    if (sel.isEmpty) return;
                    final nextType = sel.first;
                    final list = nextType == 'universe' ? _universes : _series;
                    final nextId = list.isNotEmpty
                        ? (list.first['id'] as num?)?.toInt()
                        : null;
                    setState(() {
                      _sourceType = nextType;
                      _selectedSourceId = nextId;
                      _universeChars = const [];
                      _selectedCharKeys.clear();
                      _actionMessage = null;
                    });
                    if (nextType == 'universe' && nextId != null) {
                      _fetchUniverseCharacters(nextId);
                    }
                  },
                ),
              ),
              const SizedBox(height: 12),
              if (activeList.isEmpty)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cardColor,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: borderColor),
                  ),
                  child: Text(
                    _sourceType == 'universe'
                        ? s.tr(
                            'No Universe created yet. Switch to Series or create a Universe from My Series.',
                            'Belum ada Universe. Pindah ke Seri Lain atau buat Universe di Karya Saya.',
                          )
                        : s.tr(
                            'No other series available to import from.',
                            'Belum ada seri lain yang bisa diimpor.',
                          ),
                    style: TextStyle(color: secondaryText, fontSize: 12.5),
                  ),
                )
              else ...[
                Container(
                  decoration: BoxDecoration(
                    color: cardColor,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: borderColor),
                  ),
                  child: Column(
                    children: [
                      for (final src in activeList)
                        _buildSourceTile(
                          src: src,
                          isUniverse: _sourceType == 'universe',
                          selected:
                              _selectedSourceId == (src['id'] as num?)?.toInt(),
                          accentColor: accentColor,
                          primaryText: primaryText,
                          secondaryText: secondaryText,
                          s: s,
                        ),
                    ],
                  ),
                ),
                if (_sourceType == 'universe' && _selectedSourceId != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    s.tr(
                      'Select characters to import',
                      'Pilih tokoh yang ingin diimpor',
                    ),
                    style: TextStyle(
                      color: primaryText,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (_loadingUniverseChars)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: accentColor,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            s.tr(
                              'Loading Universe cast...',
                              'Memuat tokoh Universe...',
                            ),
                            style: TextStyle(color: secondaryText, fontSize: 12),
                          ),
                        ],
                      ),
                    )
                  else if (_universeChars.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: cardColor,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: borderColor),
                      ),
                      child: Text(
                        s.tr(
                          'This Universe has no saved characters yet. You can save your current cast into it below.',
                          'Universe ini belum memiliki tokoh tersimpan. Kamu bisa menyimpan tokoh seri ini ke Universe di bawah.',
                        ),
                        style: TextStyle(color: secondaryText, fontSize: 12),
                      ),
                    )
                  else
                    Container(
                      decoration: BoxDecoration(
                        color: cardColor,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: borderColor),
                      ),
                      child: Column(
                        children: [
                          for (final ch in _universeChars)
                            CheckboxListTile(
                              dense: true,
                              activeColor: accentColor,
                              value: _selectedCharKeys.contains(
                                (ch['char_key'] ?? '').toString().trim(),
                              ),
                              onChanged: (checked) {
                                final key =
                                    (ch['char_key'] ?? '').toString().trim();
                                if (key.isEmpty) return;
                                setState(() {
                                  if (checked == true) {
                                    _selectedCharKeys.add(key);
                                  } else {
                                    _selectedCharKeys.remove(key);
                                  }
                                });
                              },
                              title: Text(
                                (ch['display_name'] ?? ch['char_key'] ?? '')
                                    .toString(),
                                style: TextStyle(
                                  color: primaryText,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle:
                                  (ch['handle'] ?? '').toString().isNotEmpty
                                  ? Text(
                                      '@${ch['handle']}',
                                      style: TextStyle(
                                        color: secondaryText,
                                        fontSize: 11.5,
                                      ),
                                    )
                                  : null,
                            ),
                        ],
                      ),
                    ),
                ],
                const SizedBox(height: 14),
                FilledButton.icon(
                  key: const Key('unified_cast_import_confirm_btn'),
                  style: FilledButton.styleFrom(
                    backgroundColor: accentColor,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(double.infinity, 48),
                  ),
                  onPressed:
                      _importing ||
                          _selectedSourceId == null ||
                          (_sourceType == 'universe' && _universeChars.isEmpty)
                      ? null
                      : _runImport,
                  icon: _importing
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.group_add_rounded, size: 18),
                  label: Text(
                    _importing
                        ? s.tr('Importing...', 'Mengimpor tokoh...')
                        : s.tr(
                            'Import Cast (Safe / Non-Destructive)',
                            'Impor Tokoh (Aman / Tanpa Hapus)',
                          ),
                  ),
                ),
              ],
              if (widget.currentCastToSave.isNotEmpty &&
                  _universes.isNotEmpty) ...[
                const SizedBox(height: 18),
                Divider(color: borderColor),
                const SizedBox(height: 10),
                Text(
                  s.tr(
                    'Save Current Series Cast to Universe',
                    'Simpan Tokoh Seri Ini ke Universe',
                  ),
                  style: TextStyle(
                    color: primaryText,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<int>(
                  initialValue: _universes.any(
                    (u) => (u['id'] as num?)?.toInt() == _saveTargetUniverseId,
                  )
                      ? _saveTargetUniverseId
                      : (_universes.first['id'] as num?)?.toInt(),
                  isExpanded: true,
                  dropdownColor: cardColor,
                  style: TextStyle(color: primaryText, fontSize: 13),
                  decoration: InputDecoration(
                    labelText: s.tr('Target Universe', 'Pilih Universe Tujuan'),
                    labelStyle: TextStyle(color: secondaryText),
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: [
                    for (final u in _universes)
                      DropdownMenuItem<int>(
                        value: (u['id'] as num).toInt(),
                        child: Text(
                          (u['name'] ?? 'Universe').toString(),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) => setState(() => _saveTargetUniverseId = v),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: accentColor,
                    side: BorderSide(color: accentColor),
                    minimumSize: const Size(double.infinity, 48),
                  ),
                  onPressed: _savingToUniverse
                      ? null
                      : _saveCurrentCastToUniverse,
                  icon: const Icon(Icons.public_rounded, size: 18),
                  label: Text(
                    _savingToUniverse
                        ? s.tr('Saving to Universe...', 'Menyimpan ke Universe...')
                        : s.tr(
                            'Save ${widget.currentCastToSave.length} Character(s) to Universe',
                            'Simpan ${widget.currentCastToSave.length} Tokoh ke Universe',
                          ),
                  ),
                ),
              ],
            ],
            if (_actionMessage != null) ...[
              const SizedBox(height: 10),
              Text(
                _actionMessage!,
                style: TextStyle(
                  color: accentColor,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSourceTile({
    required Map<String, dynamic> src,
    required bool isUniverse,
    required bool selected,
    required Color accentColor,
    required Color primaryText,
    required Color secondaryText,
    required AppStrings s,
  }) {
    final id = (src['id'] as num?)?.toInt();
    final title = (isUniverse ? src['name'] : src['title'] ?? '').toString();
    final charCount = (src['character_count'] as num?)?.toInt() ?? 0;
    final subtitle = isUniverse
        ? s.tr(
            '$charCount character(s) · ${(src['series_count'] as num?)?.toInt() ?? 0} series',
            '$charCount tokoh · ${(src['series_count'] as num?)?.toInt() ?? 0} seri',
          )
        : s.tr(
            '$charCount character(s) · ${(src['au_type'] ?? 'classic').toString().toUpperCase()}',
            '$charCount tokoh · ${(src['au_type'] ?? 'classic').toString().toUpperCase()}',
          );

    return ListTile(
      minTileHeight: 52,
      selected: selected,
      leading: Icon(
        selected
            ? Icons.radio_button_checked_rounded
            : Icons.radio_button_off_rounded,
        color: selected ? accentColor : secondaryText,
      ),
      title: Text(
        title.isEmpty ? 'Untitled' : title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: primaryText,
          fontSize: 13.5,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(color: secondaryText, fontSize: 11.5),
      ),
      onTap: id == null
          ? null
          : () {
              setState(() {
                _selectedSourceId = id;
                _actionMessage = null;
              });
              if (isUniverse) {
                _fetchUniverseCharacters(id);
              }
            },
    );
  }
}
