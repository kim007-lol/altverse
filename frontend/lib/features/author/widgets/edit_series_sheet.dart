import 'package:flutter/material.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/image_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/user_message.dart';
import '../studio/classic_fase3_ecosystem_logic.dart';
import 'series_genre_selector.dart';

class EditSeriesSheet extends StatefulWidget {
  const EditSeriesSheet({super.key, required this.series});

  final Map<String, dynamic> series;

  @override
  State<EditSeriesSheet> createState() => _EditSeriesSheetState();
}

class _EditSeriesSheetState extends State<EditSeriesSheet> {
  late final TextEditingController _title;
  late final TextEditingController _penName;
  late final TextEditingController _description;
  Set<int> _selectedGenreIds = {};
  List<SeriesGenreOption> _genres = const [];
  List<Map<String, dynamic>> _universes = const [];
  int? _selectedUniverseId;
  bool _loadingUniverses = true;
  String _coverUrl = '';
  String? _error;
  bool _loadingGenres = true;
  bool _saving = false;
  bool _uploadingCover = false;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: '${widget.series['title'] ?? ''}');
    _penName = TextEditingController(
      text: '${widget.series['pen_name'] ?? ''}',
    );
    _description = TextEditingController(
      text:
          '${widget.series['synopsis'] ?? widget.series['description'] ?? ''}',
    );
    _selectedUniverseId = (widget.series['universe_id'] as num?)?.toInt();
    _coverUrl =
        '${widget.series['cover_url'] ?? widget.series['cover_image'] ?? ''}';
    final existing = widget.series['genres'];
    if (existing is List) {
      _selectedGenreIds = {
        for (final value in existing)
          if (value is Map && value['id'] is num) (value['id'] as num).toInt(),
      };
    }
    _loadGenres();
    _loadUniverses();
  }

  @override
  void dispose() {
    _title.dispose();
    _penName.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _loadUniverses() async {
    try {
      final res = await ApiService.listUniverses();
      if (!mounted) return;
      if (res.success && res.payload is Map) {
        final raw = (res.payload as Map)['universes'];
        setState(() {
          _universes = raw is List
              ? raw
                    .whereType<Map>()
                    .map((e) => Map<String, dynamic>.from(e))
                    .toList()
              : const [];
          _loadingUniverses = false;
        });
      } else {
        setState(() => _loadingUniverses = false);
      }
    } catch (_) {
      if (mounted) setState(() => _loadingUniverses = false);
    }
  }

  Future<void> _loadGenres() async {
    setState(() {
      _loadingGenres = true;
      _error = null;
    });
    try {
      final response = await ApiService.get(ApiEndpoints.genres);
      if (!mounted) return;
      final raw = response.payload;
      if (response.success && raw is List) {
        setState(() {
          _genres = raw
              .map(SeriesGenreOption.fromJson)
              .whereType<SeriesGenreOption>()
              .toList();
          _loadingGenres = false;
        });
      } else {
        setState(() {
          _loadingGenres = false;
          _error = AppStrings.current.tr(
            'Categories could not be loaded. Please try again.',
            'Kategori belum dapat dimuat. Coba lagi.',
          );
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loadingGenres = false;
          _error = AppStrings.current.tr(
            'Categories could not be loaded. Check your connection and try again.',
            'Kategori belum dapat dimuat. Periksa koneksi lalu coba lagi.',
          );
        });
      }
    }
  }

  Future<void> _uploadCover() async {
    final file = await ImageService.pickForUpload();
    if (file == null || !mounted) return;
    setState(() {
      _uploadingCover = true;
      _error = null;
    });
    try {
      final response = await ApiService.uploadMedia(file);
      if (!mounted) return;
      if (!response.success) {
        setState(() => _error = userMessage(response));
        return;
      }
      final payload = response.payload is Map
          ? response.payload as Map
          : const {};
      final url =
          '${payload['public_url'] ?? payload['path'] ?? payload['url'] ?? ''}'
              .trim();
      if (url.isEmpty) {
        setState(
          () => _error = AppStrings.current.tr(
            'Cover could not be saved. Please upload again.',
            'Cover belum berhasil disimpan. Coba unggah lagi.',
          ),
        );
      } else {
        setState(() => _coverUrl = url);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = AppStrings.current.tr(
            'Cover could not be uploaded. Check your connection and try again.',
            'Cover belum dapat diunggah. Periksa koneksi lalu coba lagi.',
          ),
        );
      }
    } finally {
      ImageService.cleanupTemp([file]);
      if (mounted) setState(() => _uploadingCover = false);
    }
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(
        () => _error = AppStrings.current.tr(
          'Series title is required.',
          'Judul series wajib diisi.',
        ),
      );
      return;
    }
    if (_selectedGenreIds.isEmpty) {
      setState(
        () => _error = AppStrings.current.tr(
          'Select at least one category for this series.',
          'Pilih minimal satu kategori untuk series ini.',
        ),
      );
      return;
    }
    final penCheck = validatePenName(_penName.text);
    if (!penCheck.isValid) {
      setState(
        () => _error = AppStrings.current.tr(
          penCheck.errorEn ?? 'Pen name is too long.',
          penCheck.errorId ?? 'Nama pena terlalu panjang.',
        ),
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final response = await ApiService.put(
        ApiEndpoints.authorSeriesUpdate((widget.series['id'] as num).toInt()),
        body: {
          'title': title,
          'synopsis': _description.text.trim(),
          'description': _description.text.trim(),
          'cover_url': _coverUrl.trim(),
          'genre_ids': _selectedGenreIds.toList()..sort(),
          'universe_id': _selectedUniverseId,
          'pen_name': penCheck.normalized,
        },
      );
      if (!mounted) return;
      if (response.success) {
        Navigator.of(context).pop(true);
      } else {
        setState(() => _error = userMessage(response));
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = AppStrings.current.tr(
            'Changes could not be saved. Check your connection and try again.',
            'Perubahan belum tersimpan. Periksa koneksi lalu coba lagi.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final s = context.strings;
    final cover = ApiService.getImageUrl(_coverUrl);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          10,
          20,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: tokens.border,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                s.editSeriesTitle,
                style: TextStyle(
                  color: tokens.textPrimary,
                  fontFamily: tokens.displayFamily,
                  fontWeight: FontWeight.w800,
                  fontSize: 21,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                s.tr(
                  'Update title, synopsis, cover, and categories.',
                  'Perbarui judul, sinopsis, cover, dan kategori.',
                ),
                style: TextStyle(color: tokens.textSecondary, fontSize: 13),
              ),
              const SizedBox(height: 18),
              TextField(
                controller: _title,
                maxLength: 512,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: s.tr('Series title', 'Judul series'),
                  border: const OutlineInputBorder(),
                  counterText: '',
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _penName,
                maxLength: kSeriesPenNameMaxLength,
                decoration: InputDecoration(
                  labelText: s.tr(
                    'Pen Name (Optional)',
                    'Nama Pena (Opsional)',
                  ),
                  hintText: s.tr(
                    'Alias shown on this series (max 120 chars)',
                    'Nama pena khusus seri ini (maks 120 karakter)',
                  ),
                  border: const OutlineInputBorder(),
                  counterText: '',
                ),
              ),
              const SizedBox(height: 12),
              if (_loadingUniverses)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    s.tr('Loading universes...', 'Memuat daftar Universe...'),
                    style: TextStyle(color: tokens.textSecondary, fontSize: 12),
                  ),
                )
              else
                DropdownButtonFormField<int?>(
                  initialValue: _universes.any(
                    (u) => (u['id'] as num?)?.toInt() == _selectedUniverseId,
                  )
                      ? _selectedUniverseId
                      : null,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: s.tr(
                      'Story Universe (Optional)',
                      'Universe Dunia Cerita (Opsional)',
                    ),
                    border: const OutlineInputBorder(),
                  ),
                  items: [
                    DropdownMenuItem<int?>(
                      value: null,
                      child: Text(s.tr('No Universe', 'Tanpa Universe')),
                    ),
                    for (final u in _universes)
                      DropdownMenuItem<int?>(
                        value: (u['id'] as num?)?.toInt(),
                        child: Text(
                          (u['name'] ?? 'Universe').toString(),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: _saving
                      ? null
                      : (v) => setState(() => _selectedUniverseId = v),
                ),
              const SizedBox(height: 12),
              TextField(
                controller: _description,
                maxLines: 4,
                maxLength: 10000,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: s.tr(
                    'Description / synopsis',
                    'Deskripsi / sinopsis',
                  ),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Cover',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: tokens.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Container(
                    width: 64,
                    height: 88,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: tokens.surfaceSecondary,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: tokens.border),
                    ),
                    child: cover.isEmpty
                        ? Icon(
                            Icons.image_outlined,
                            color: tokens.textSecondary,
                          )
                        : Image.network(
                            cover,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) => Icon(
                              Icons.image_outlined,
                              color: tokens.textSecondary,
                            ),
                          ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _saving || _uploadingCover
                          ? null
                          : _uploadCover,
                      icon: _uploadingCover
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.upload_outlined),
                      label: Text(
                        _uploadingCover
                            ? s.tr('Uploading cover...', 'Mengunggah cover...')
                            : s.tr('Choose new cover', 'Pilih cover baru'),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                s.tr('Category', 'Kategori'),
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: tokens.textPrimary,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                s.tr(
                  'Choose one or more categories.',
                  'Pilih satu atau beberapa kategori.',
                ),
                style: TextStyle(color: tokens.textSecondary, fontSize: 12),
              ),
              const SizedBox(height: 8),
              if (_loadingGenres)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                )
              else
                SeriesGenreSelector(
                  genres: _genres,
                  selectedIds: _selectedGenreIds,
                  enabled: !_saving,
                  onChanged: (ids) => setState(() => _selectedGenreIds = ids),
                ),
              if (!_loadingGenres && _genres.isEmpty)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _saving ? null : _loadGenres,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: Text(
                      s.tr('Retry loading categories', 'Coba muat ulang kategori'),
                    ),
                  ),
                ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: const TextStyle(color: Colors.red, fontSize: 12),
                ),
              ],
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _saving
                          ? null
                          : () => Navigator.of(context).pop(false),
                      child: Text(s.cancel),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: _saving || _loadingGenres || _genres.isEmpty
                          ? null
                          : _save,
                      child: Text(
                        _saving ? s.saving : s.saveChanges,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
