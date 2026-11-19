import 'dart:io';
import 'package:flutter/material.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/image_service.dart';
import '../../../core/services/upload_limits.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/pop_panel.dart';
import '../../../core/utils/user_message.dart';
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
  final _synopsisCtrl = TextEditingController();
  final _sourceCtrl = TextEditingController();
  Set<int> _selectedGenreIds = {};
  List<SeriesGenreOption> _genres = const [];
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
    _synopsisCtrl.dispose();
    _sourceCtrl.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _loadGenres();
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
          _errorMessage = 'Kategori belum dapat dimuat. Coba lagi.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loadingGenres = false;
          _errorMessage =
              'Kategori belum dapat dimuat. Periksa koneksi lalu coba lagi.';
        });
      }
    }
  }

  Future<void> _pickCover() async {
    final file = await ImageService.pickForUpload();
    if (file == null) return;

    final limits = UploadLimits.current;
    if (!limits.canSend(false, file.lengthSync())) {
      setState(
        () => _errorMessage =
            'Cover terlalu besar (maks ${ImageService.formatFileSize(limits.ingestImageBytes)}). '
            'Pilih file lain atau ekspor ulang dengan resolusi lebih kecil.',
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
    if (_titleCtrl.text.trim().isEmpty) {
      setState(() => _errorMessage = 'Judul Series wajib diisi');
      return;
    }
    if (_loadingGenres || _genres.isEmpty) {
      setState(
        () => _errorMessage =
            'Daftar kategori belum siap. Muat ulang sebelum membuat series.',
      );
      return;
    }
    if (_selectedGenreIds.isEmpty) {
      setState(() => _errorMessage = 'Pilih minimal satu kategori.');
      return;
    }
    if (_synopsisCtrl.text.trim().isEmpty) {
      setState(() => _errorMessage = 'Sinopsis wajib diisi');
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
            () => _errorMessage =
                'Cover belum berhasil disimpan. Coba unggah lagi.',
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
        final seriesId = body['id'];
        final seriesTitle = _titleCtrl.text.trim();

        setState(() => _isUploading = true);

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Series berhasil dibuat! Lanjut tambah episode'),
              backgroundColor: Colors.green,
            ),
          );

          if (seriesId != null) {
            Navigator.of(context).pushReplacement(
              MaterialPageRoute(
                builder: (_) => EpisodeManagementScreen(
                  seriesId: seriesId,
                  seriesTitle: seriesTitle,
                ),
              ),
            );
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
              : 'Gagal membuat Series. Coba lagi ya.';
        });
      }
    } catch (e) {
      setState(
        () => _errorMessage =
            'Error: tidak dapat terhubung ke server. Periksa koneksi internet.',
      );
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);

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
                      title: 'Buat Series',
                      subtitle: 'Bagikan ceritamu kepada ribuan pembaca AU',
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
                                  'Upload Cover',
                                  style: TextStyle(
                                    fontFamily: tokens.displayFamily,
                                    fontSize: 13,
                                    color: tokens.textPrimary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Auto-compressed',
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
                                      child: const Text(
                                        'Ubah cover',
                                        style: TextStyle(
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
              _label('Pilih Format Cerita AU *', tokens),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _formatOptionCard(
                      keyName: 'classic',
                      title: 'AU Classic',
                      subtitle: 'Thread X, Chat WA, Narasi & Upload Gambar',
                      icon: Icons.forum_outlined,
                      tokens: tokens,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _formatOptionCard(
                      keyName: 'modern',
                      title: 'AU Modern',
                      subtitle: 'Simulasi HP Interaktif (Lockscreen, IG, Call)',
                      icon: Icons.smartphone_rounded,
                      tokens: tokens,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // ─── Title ───
              _label('Judul Series *', tokens),
              const SizedBox(height: 8),
              _inputField(
                controller: _titleCtrl,
                hint: 'Judul cerita series kamu',
                tokens: tokens,
              ),
              const SizedBox(height: 20),

              // ─── Genre ───
              _label('Kategori *', tokens),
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
                    label: const Text('Coba muat ulang kategori'),
                  ),
                ),
              if (_selectedGenreIds.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  '${_selectedGenreIds.length} kategori dipilih',
                  style: TextStyle(color: tokens.textSecondary, fontSize: 11),
                ),
              ],
              const SizedBox(height: 20),

              // ─── Age Rating ───
              _label('Age Rating *', tokens),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: _ageRatings.map((rating) {
                  final selected = _selectedAgeRating == rating;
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
                        rating,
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
              _label('Sinopsis *', tokens),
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
                    hintText: 'Tulis sinopsis cerita yang memikat pembaca...',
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

              // ─── Optional Source URL (Wattpad / Referensi) ───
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
                            'Link Wattpad / Referensi Cerita (Opsional)',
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
                      'Jika diisi, pembaca akan melihat penanda & tombol khusus di halaman series untuk membuka karya Wattpad / cerita referensimu.',
                      style: TextStyle(
                        fontFamily: tokens.fontFamily,
                        fontSize: 11.5,
                        height: 1.4,
                        color: tokens.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _label('URL Karya Wattpad / Sumber', tokens),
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
                label: 'Buat Series',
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
