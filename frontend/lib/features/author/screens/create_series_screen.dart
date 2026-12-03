import 'dart:io';
import 'package:flutter/material.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/image_service.dart';
import '../../../core/services/upload_limits.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/pop_panel.dart';
import '../../../core/utils/user_message.dart';
import '../studio/classic_fase3_ecosystem_logic.dart';
import '../widgets/series_genre_selector.dart';
import 'episode_management_screen.dart';

class CreateSeriesScreen extends StatefulWidget {
  final VoidCallback? onBack;
  const CreateSeriesScreen({super.key, this.onBack});

  @override
  State<CreateSeriesScreen> createState() => _CreateSeriesScreenState();
}

class _CreateSeriesScreenState extends State<CreateSeriesScreen> {
  final _titleCtrl = TextEditingController();
  final _penNameCtrl = TextEditingController();
  final _synopsisCtrl = TextEditingController();
  final _sourceCtrl = TextEditingController();
  Set<int> _selectedGenreIds = {};
  List<SeriesGenreOption> _genres = const [];
  List<Map<String, dynamic>> _universes = const [];
  int? _selectedUniverseId;
  bool _loadingUniverses = true;
  String _selectedAgeRating = 'all';
  String _selectedAuType = 'classic';
  File? _coverFile;
  String _coverUrl = '';
  bool _isUploading = false;
  bool _loadingGenres = true;
  String? _errorMessage;

  final List<String> _ageRatings = ['all', '13+', '17+', '18+'];
  @override
  void dispose() {
    _titleCtrl.dispose();
    _penNameCtrl.dispose();
    _synopsisCtrl.dispose();
    _sourceCtrl.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _loadGenres();
    _loadUniverses();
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
      _errorMessage = null;
    });
    try {
      final response = await ApiService.get(ApiEndpoints.genres);
      if (!mounted) return;
      if (response.success && response.payload is List) {
        setState(() {
          _genres = (response.payload as List)
              .map(SeriesGenreOption.fromJson)
              .whereType<SeriesGenreOption>()
              .toList();
          _loadingGenres = false;
        });
      } else {
        setState(() {
          _loadingGenres = false;
          _errorMessage = AppStrings.current.tr(
            'Unable to load categories. Please try again.',
            'Kategori belum dapat dimuat. Coba lagi.',
          );
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loadingGenres = false;
          _errorMessage = AppStrings.current.tr(
            'Unable to load categories. Check your connection and try again.',
            'Kategori belum dapat dimuat. Periksa koneksi lalu coba lagi.',
          );
        });
      }
    }
  }

  Future<void> _pickCover() async {
    final file = await ImageService.pickForUpload();
    if (file == null) return;

    final limits = UploadLimits.current;
    if (!limits.canSend(false, file.lengthSync())) {
      final maxLabel = ImageService.formatFileSize(limits.ingestImageBytes);
      setState(
        () => _errorMessage = AppStrings.current.tr(
          'Cover is too large (max $maxLabel). Choose another file or export at a lower resolution.',
          'Cover terlalu besar (maks $maxLabel). Pilih file lain atau ekspor ulang dengan resolusi lebih kecil.',
        ),
      );
      return;
    }

    setState(() {
      _coverFile = file;
      _coverUrl = '';
      _errorMessage = null;
    });
  }

  Future<void> _submit() async {
    final s = AppStrings.current;
    if (_titleCtrl.text.trim().isEmpty) {
      setState(
        () => _errorMessage = s.tr(
          'Series title is required',
          'Judul Series wajib diisi',
        ),
      );
      return;
    }
    if (_loadingGenres || _genres.isEmpty) {
      setState(
        () => _errorMessage = s.tr(
          'Category list is not ready yet. Reload before creating a series.',
          'Daftar kategori belum siap. Muat ulang sebelum membuat series.',
        ),
      );
      return;
    }
    if (_selectedGenreIds.isEmpty) {
      setState(
        () => _errorMessage = s.tr(
          'Select at least one category.',
          'Pilih minimal satu kategori.',
        ),
      );
      return;
    }
    final penCheck = validatePenName(_penNameCtrl.text);
    if (!penCheck.isValid) {
      setState(
        () => _errorMessage = s.tr(
          penCheck.errorEn ?? 'Pen name is too long.',
          penCheck.errorId ?? 'Nama pena terlalu panjang.',
        ),
      );
      return;
    }
    if (_synopsisCtrl.text.trim().isEmpty) {
      setState(
        () => _errorMessage = s.tr(
          'Synopsis is required',
          'Sinopsis wajib diisi',
        ),
      );
      return;
    }

    setState(() {
      _isUploading = true;
      _errorMessage = null;
    });

    try {
      var coverUrl = _coverUrl;
      if (_coverFile != null) {
        final file = _coverFile!;
        final upload = await ApiService.uploadMedia(file);
        if (!upload.success) {
          setState(() => _errorMessage = userMessage(upload));
          return;
        }
        final data = upload.payload is Map ? upload.payload as Map : const {};
        coverUrl = '${data['public_url'] ?? data['path'] ?? data['url'] ?? ''}'
            .trim();
        if (coverUrl.isEmpty) {
          setState(
            () => _errorMessage = s.tr(
              'Cover could not be saved. Please upload again.',
              'Cover belum berhasil disimpan. Coba unggah lagi.',
            ),
          );
          return;
        }
        ImageService.cleanupTemp([file]);
        setState(() {
          _coverFile = null;
          _coverUrl = coverUrl;
        });
      }
      final payload = <String, dynamic>{
        'title': _titleCtrl.text.trim(),
        'synopsis': _synopsisCtrl.text.trim(),
        'description': _synopsisCtrl.text.trim(),
        'genre_ids': _selectedGenreIds.toList()..sort(),
        'cover_url': coverUrl,
        'age_rating': _selectedAgeRating,
        'au_type': _selectedAuType,
        if (_selectedUniverseId != null) 'universe_id': _selectedUniverseId,
        if (penCheck.normalized.isNotEmpty) 'pen_name': penCheck.normalized,
      };
      if (_sourceCtrl.text.trim().isNotEmpty) {
        payload['source_url'] = _sourceCtrl.text.trim();
      }
      final response = await ApiService.post(
        ApiEndpoints.authorSeries,
        body: payload,
      );

      final body = response.payload;

      if (response.success) {
        final seriesId = (body is Map ? (body['id'] as num?)?.toInt() : null);
        final seriesTitle = _titleCtrl.text.trim();

        if (mounted) {
          setState(() => _isUploading = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                s.tr(
                  'Series created! Continue by adding an episode',
                  'Series berhasil dibuat! Lanjut tambah episode',
                ),
              ),
              backgroundColor: Colors.green,
            ),
          );

          if (seriesId != null) {
            if (widget.onBack != null) {
              widget.onBack!();
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => EpisodeManagementScreen(
                    seriesId: seriesId,
                    seriesTitle: seriesTitle,
                  ),
                ),
              );
            } else {
              Navigator.of(context).pushReplacement(
                MaterialPageRoute(
                  builder: (_) => EpisodeManagementScreen(
                    seriesId: seriesId,
                    seriesTitle: seriesTitle,
                  ),
                ),
              );
            }
          } else {
            if (widget.onBack != null) {
              widget.onBack!();
            } else {
              Navigator.pop(context);
            }
          }
        }
      } else {
        final envelope = response.data;
        final serverMessage = envelope is Map ? envelope['message'] : null;
        setState(() {
          _errorMessage =
              (serverMessage is String &&
                  serverMessage.isNotEmpty &&
                  serverMessage != 'Success')
              ? serverMessage
              : s.tr(
                  'Failed to create series. Please try again.',
                  'Gagal membuat Series. Coba lagi ya.',
                );
        });
      }
    } catch (e) {
      setState(() => _errorMessage = s.networkOfflineMessage);
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final s = context.strings;

    return Scaffold(
      backgroundColor: tokens.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                children: [
                  PopPanel(
                    onTap: widget.onBack ?? () => Navigator.pop(context),
                    padding: const EdgeInsets.all(8),
                    borderRadius: tokens.buttonRadius,
                    shadowOffset: const Offset(2, 2),
                    backgroundColor: tokens.surface,
                    child: Icon(
                      Icons.arrow_back_rounded,
                      color: tokens.textPrimary,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: PopSectionTitle(
                      title: s.createSeriesTitle,
                      subtitle: s.tr(
                        'Share your story with thousands of AU readers',
                        'Bagikan ceritamu kepada ribuan pembaca AU',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // ─── Error Message ───
              if (_errorMessage != null) ...[
                PopPanel(
                  padding: const EdgeInsets.all(12),
                  borderRadius: tokens.cardRadius,
                  shadowOffset: const Offset(2, 2),
                  backgroundColor: const Color(0xFFFFEBEE),
                  borderColor: Colors.red[700]!,
                  child: Row(
                    children: [
                      Icon(
                        Icons.error_outline_rounded,
                        color: Colors.red[700],
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: TextStyle(
                            fontFamily: tokens.fontFamily,
                            color: Colors.red[900],
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // ─── Cover Upload ───
              Center(
                child: GestureDetector(
                  onTap: _pickCover,
                  child: PopPanel(
                    padding: EdgeInsets.zero,
                    borderRadius: tokens.cardRadius,
                    shadowOffset: const Offset(3, 3),
                    backgroundColor: tokens.surface,
                    child: Container(
                      height: 210,
                      width: 150,
                      decoration: BoxDecoration(
                        color: tokens.surfaceSecondary,
                        borderRadius: BorderRadius.circular(
                          tokens.cardRadius - 1,
                        ),
                        image: _coverFile != null
                            ? DecorationImage(
                                image: FileImage(_coverFile!),
                                fit: BoxFit.cover,
                              )
                            : null,
                      ),
                      child: _coverFile == null && _coverUrl.isEmpty
                          ? Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: tokens.accent.withValues(
                                      alpha: 0.15,
                                    ),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: tokens.border,
                                      width: 1.5,
                                    ),
                                  ),
                                  child: Icon(
                                    Icons.add_photo_alternate_outlined,
                                    size: 32,
                                    color: tokens.accent,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  s.tr('Upload Cover', 'Unggah Cover'),
                                  style: TextStyle(
                                    fontFamily: tokens.displayFamily,
                                    fontSize: 13,
                                    color: tokens.textPrimary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  s.tr('Auto-compressed', 'Kompres otomatis'),
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: tokens.textSecondary,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            )
                          : _coverFile != null
                          ? Align(
                              alignment: Alignment.bottomRight,
                              child: Container(
                                margin: const EdgeInsets.all(6),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black87,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: Colors.white24,
                                    width: 1,
                                  ),
                                ),
                                child: Text(
                                  ImageService.formatFileSize(
                                    _coverFile!.lengthSync(),
                                  ),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 9,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            )
                          : ClipRRect(
                              borderRadius: BorderRadius.circular(
                                tokens.cardRadius - 1,
                              ),
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  Image.network(
                                    ApiService.getImageUrl(_coverUrl),
                                    fit: BoxFit.cover,
                                    errorBuilder:
                                        (context, error, stackTrace) => Icon(
                                          Icons.broken_image_outlined,
                                          color: tokens.textSecondary,
                                        ),
                                  ),
                                  Positioned(
                                    right: 6,
                                    bottom: 6,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.black87,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        s.tr('Change cover', 'Ubah cover'),
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // ─── Format Gate (AU Classic vs AU Modern) ───
              _label('${s.seriesFormatLabel} *', tokens),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _formatOptionCard(
                      keyName: 'classic',
                      title: 'AU Classic',
                      subtitle: s.tr(
                        'X threads, WA chat, narration & image uploads',
                        'Thread X, Chat WA, Narasi & Upload Gambar',
                      ),
                      icon: Icons.forum_outlined,
                      tokens: tokens,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _formatOptionCard(
                      keyName: 'modern',
                      title: 'AU Modern',
                      subtitle: s.tr(
                        'Interactive Phone Sim (Lockscreen, IG, Call)',
                        'Simulasi HP Interaktif (Lockscreen, IG, Call)',
                      ),
                      icon: Icons.smartphone_rounded,
                      tokens: tokens,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // ─── Title ───
              _label('${s.seriesTitleLabel} *', tokens),
              const SizedBox(height: 8),
              _inputField(
                controller: _titleCtrl,
                hint: s.tr('Your series story title', 'Judul cerita series kamu'),
                tokens: tokens,
              ),
              const SizedBox(height: 20),

              // ─── Pen Name (Optional) ───
              _label(
                s.tr(
                  'Pen Name (${s.optionalLabel})',
                  'Nama Pena (${s.optionalLabel})',
                ),
                tokens,
              ),
              const SizedBox(height: 8),
              PopPanel(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 2,
                ),
                borderRadius: tokens.inputRadius,
                shadowOffset: const Offset(2, 2),
                backgroundColor: tokens.surface,
                child: TextFormField(
                  controller: _penNameCtrl,
                  maxLength: kSeriesPenNameMaxLength,
                  style: TextStyle(
                    fontFamily: tokens.fontFamily,
                    fontSize: 13,
                    color: tokens.textPrimary,
                  ),
                  decoration: InputDecoration(
                    hintText: s.tr(
                      'Alias shown on this series (max 120 chars)',
                      'Nama pena khusus seri ini (maks 120 karakter)',
                    ),
                    hintStyle: TextStyle(
                      fontFamily: tokens.fontFamily,
                      color: tokens.textSecondary,
                      fontSize: 12.5,
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    counterText: '',
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // ─── Universe (Optional) ───
              _label(
                s.tr(
                  'Story Universe (${s.optionalLabel})',
                  'Universe Dunia Cerita (${s.optionalLabel})',
                ),
                tokens,
              ),
              const SizedBox(height: 8),
              PopPanel(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 4,
                ),
                borderRadius: tokens.inputRadius,
                shadowOffset: const Offset(2, 2),
                backgroundColor: tokens.surface,
                child: _loadingUniverses
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          s.tr(
                            'Loading universes...',
                            'Memuat daftar Universe...',
                          ),
                          style: TextStyle(
                            fontSize: 12.5,
                            color: tokens.textSecondary,
                          ),
                        ),
                      )
                    : DropdownButtonHideUnderline(
                        child: DropdownButton<int?>(
                          isExpanded: true,
                          value: _universes.any(
                            (u) =>
                                (u['id'] as num?)?.toInt() ==
                                _selectedUniverseId,
                          )
                              ? _selectedUniverseId
                              : null,
                          dropdownColor: tokens.surface,
                          style: TextStyle(
                            fontFamily: tokens.fontFamily,
                            fontSize: 13,
                            color: tokens.textPrimary,
                          ),
                          items: [
                            DropdownMenuItem<int?>(
                              value: null,
                              child: Text(
                                s.tr('No Universe', 'Tanpa Universe'),
                              ),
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
                          onChanged: (v) =>
                              setState(() => _selectedUniverseId = v),
                        ),
                      ),
              ),
              const SizedBox(height: 20),

              // ─── Genre ───
              _label(s.tr('Categories *', 'Kategori *'), tokens),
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
                  onChanged: (ids) => setState(() => _selectedGenreIds = ids),
                ),
              if (!_loadingGenres && _genres.isEmpty)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _isUploading ? null : _loadGenres,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: Text(
                      s.tr('Reload categories', 'Coba muat ulang kategori'),
                    ),
                  ),
                ),
              if (_selectedGenreIds.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  s.tr(
                    '${_selectedGenreIds.length} categories selected',
                    '${_selectedGenreIds.length} kategori dipilih',
                  ),
                  style: TextStyle(color: tokens.textSecondary, fontSize: 11),
                ),
              ],
              const SizedBox(height: 20),

              // ─── Age Rating ───
              _label(s.tr('Age Rating *', 'Batas Usia *'), tokens),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: _ageRatings.map((rating) {
                  final selected = _selectedAgeRating == rating;
                  final ratingLabel =
                      rating == 'all' ? s.seriesFilterAll : rating;
                  return GestureDetector(
                    onTap: () {
                      setState(() => _selectedAgeRating = rating);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: selected ? tokens.accent : tokens.surface,
                        borderRadius: BorderRadius.circular(
                          tokens.buttonRadius,
                        ),
                        border: Border.all(
                          color: tokens.border,
                          width: tokens.borderWidth,
                        ),
                        boxShadow: selected
                            ? [
                                BoxShadow(
                                  color: tokens.border,
                                  offset: const Offset(2, 2),
                                  blurRadius: 0,
                                ),
                              ]
                            : null,
                      ),
                      child: Text(
                        ratingLabel,
                        style: TextStyle(
                          fontFamily: tokens.fontFamily,
                          fontSize: 12,
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w600,
                          color: selected ? Colors.white : tokens.textPrimary,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 20),

              // ─── Synopsis ───
              _label('${s.seriesSynopsisLabel} *', tokens),
              const SizedBox(height: 8),
              PopPanel(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                borderRadius: tokens.inputRadius,
                shadowOffset: const Offset(2, 2),
                backgroundColor: tokens.surface,
                child: TextFormField(
                  controller: _synopsisCtrl,
                  maxLines: 5,
                  style: TextStyle(
                    fontFamily: tokens.fontFamily,
                    fontSize: 13,
                    color: tokens.textPrimary,
                  ),
                  decoration: InputDecoration(
                    hintText: s.tr(
                      'Write a captivating synopsis for your readers...',
                      'Tulis sinopsis cerita yang memikat pembaca...',
                    ),
                    hintStyle: TextStyle(
                      fontFamily: tokens.fontFamily,
                      color: tokens.textSecondary,
                      fontSize: 13,
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // ─── Optional Source URL (Wattpad / Reference) ───
              PopPanel(
                padding: const EdgeInsets.all(14),
                borderRadius: tokens.cardRadius,
                shadowOffset: const Offset(2, 2),
                backgroundColor: tokens.surface,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: const Color(
                              0xFFFF6122,
                            ).withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(
                            Icons.auto_stories_rounded,
                            color: Color(0xFFFF6122),
                            size: 16,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            s.tr(
                              'Wattpad / Story Reference Link (${s.optionalLabel})',
                              'Link Wattpad / Referensi Cerita (${s.optionalLabel})',
                            ),
                            style: TextStyle(
                              fontFamily: tokens.displayFamily,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                              color: tokens.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      s.tr(
                        'If provided, readers will see a special badge & button on the series page to open your Wattpad or reference story.',
                        'Jika diisi, pembaca akan melihat penanda & tombol khusus di halaman series untuk membuka karya Wattpad / cerita referensimu.',
                      ),
                      style: TextStyle(
                        fontFamily: tokens.fontFamily,
                        fontSize: 11.5,
                        height: 1.4,
                        color: tokens.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _label(
                      s.tr(
                        'Wattpad / Source Story URL',
                        'URL Karya Wattpad / Sumber',
                      ),
                      tokens,
                    ),
                    const SizedBox(height: 6),
                    _inputField(
                      controller: _sourceCtrl,
                      hint: 'https://www.wattpad.com/story/...',
                      tokens: tokens,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 28),

              // ─── Submit Button ───
              PopButton(
                label: s.createSeriesTitle,
                icon: Icons.create_rounded,
                isPrimary: true,
                isLoading: _isUploading,
                onPressed: _isUploading ? null : _submit,
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _label(String text, AppThemeTokens tokens) => Text(
    text,
    style: TextStyle(
      fontFamily: tokens.displayFamily,
      fontWeight: FontWeight.w700,
      fontSize: 13,
      color: tokens.textPrimary,
    ),
  );

  Widget _formatOptionCard({
    required String keyName,
    required String title,
    required String subtitle,
    required IconData icon,
    required AppThemeTokens tokens,
  }) {
    final selected = _selectedAuType == keyName;
    return GestureDetector(
      onTap: () => setState(() => _selectedAuType = keyName),
      child: PopPanel(
        padding: const EdgeInsets.all(12),
        borderRadius: tokens.cardRadius,
        shadowOffset: selected ? const Offset(3, 3) : const Offset(1.5, 1.5),
        backgroundColor: selected
            ? tokens.accent.withValues(alpha: 0.14)
            : tokens.surface,
        borderColor: selected ? tokens.accent : tokens.border,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  icon,
                  size: 18,
                  color: selected ? tokens.accent : tokens.textSecondary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                      color: tokens.textPrimary,
                    ),
                  ),
                ),
                if (selected)
                  Icon(
                    Icons.check_circle_rounded,
                    size: 16,
                    color: tokens.accent,
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              style: TextStyle(
                fontSize: 11,
                height: 1.3,
                color: tokens.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _inputField({
    required TextEditingController controller,
    required String hint,
    required AppThemeTokens tokens,
    ValueChanged<String>? onChanged,
  }) {
    return PopPanel(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      borderRadius: tokens.inputRadius,
      shadowOffset: const Offset(2, 2),
      backgroundColor: tokens.surface,
      child: TextFormField(
        controller: controller,
        onChanged: onChanged,
        style: TextStyle(
          fontFamily: tokens.fontFamily,
          fontSize: 13,
          color: tokens.textPrimary,
        ),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(
            fontFamily: tokens.fontFamily,
            color: tokens.textSecondary,
            fontSize: 13,
          ),
          border: InputBorder.none,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
        ),
      ),
    );
  }
}
