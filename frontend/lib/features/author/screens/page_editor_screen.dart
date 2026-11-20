// page_editor_screen.dart
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/services/auth_provider.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/image_service.dart';
import '../../../core/services/upload_limits.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/utils/user_message.dart';
import 'classic_studio_screen.dart';
import '../widgets/episode_music_picker.dart';
import '../widgets/ai_story_partner_sheet.dart';

class PageEditorScreen extends StatefulWidget {
  final int episodeId;
  final String episodeTitle;
  final int? seriesId;
  final bool isClassicSeries;

  const PageEditorScreen({
    super.key,
    required this.episodeId,
    required this.episodeTitle,
    this.seriesId,
    this.isClassicSeries = false,
  });

  @override
  State<PageEditorScreen> createState() => _PageEditorScreenState();
}

class _PageEditorScreenState extends State<PageEditorScreen> {
  final List<_PageItem> _pages = [];
  bool _isLoading = true;
  bool _isUploading = false;
  bool _isSaving = false;
  String? _syncedPageSnapshot;
  Future<bool>? _reorderInFlight;
  String? _errorMessage;
  int? _resolvedSeriesId;
  late bool _isClassicSeries;

  // Music state
  String? _existingMusicPath;
  String? _existingMusicTitle;
  final TextEditingController _musicTitleCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _isClassicSeries = widget.isClassicSeries;
    _resolvedSeriesId = widget.seriesId;
    _fetchPages();
    _fetchEpisodeData();
  }

  @override
  void dispose() {
    _musicTitleCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchPages() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    try {
      final response = await ApiService.get(
        ApiEndpoints.authorPages(widget.episodeId),
      );
      if (!mounted) return;
      if (!response.success || response.payload is! List) {
        setState(() {
          _errorMessage = userMessage(response, fallback: 'Gagal memuat halaman. Coba lagi ya.');
          _isLoading = false;
        });
        return;
      }
      if (response.success) {
        final data = response.payload;
        if (data is List) {
          setState(() {
            _pages.clear();
            for (var page in data) {
              _pages.add(
                _PageItem(
                  id: page['id'],
                  imagePath: page['image_path'] ?? '',
                  publicUrl: ApiService.getImageUrl(page['image_path']),
                  pageOrder: page['page_order'] ?? _pages.length + 1,
                  fileSize: page['file_size'] ?? 0,
                ),
              );
            }
            _syncedPageSnapshot = _aiSnapshot();
          });
        }
      }
      setState(() {
        _isLoading = false;
        _errorMessage = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = errorMessage(
          e,
          fallback: 'Gagal memuat halaman. Coba lagi ya.',
        );
        _isLoading = false;
      });
    }
  }

  /// Upload images through the backend, then save page metadata.
  ///
  /// Urutannya penting: file mentah dikirim apa adanya ke
  /// POST /author/uploads/media, server yang sniff + batasi + kompresi sebelum
  /// menulis ke R2, dan `path`/`stored_bytes` dari server-lah yang dicatat di
  /// metadata halaman. Presigned PUT langsung ke bucket sudah dihapus karena
  /// file yang lewat jalur itu tidak pernah terkompresi.
  Future<void> _addPages() async {
    final limits = await UploadLimits.refresh();

    final remaining = limits.maxPagesPerEpisode - _pages.length;
    if (remaining <= 0) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Maksimal ${limits.maxPagesPerEpisode} halaman per episode',
            ),
            backgroundColor: Colors.orange,
          ),
        );
      }
      return;
    }

    final files = await ImageService.pickMultipleForUpload(
      maxImages: remaining.clamp(1, limits.maxPagesPerSelection),
    );
    if (files.isEmpty) return;

    setState(() => _isUploading = true);

    int successCount = 0;
    int failCount = 0;
    int originalBytes = 0;
    int storedBytes = 0;
    String? lastError;

    if (_isClassicSeries) {
      final uploadedItems = <Map<String, dynamic>>[];
      for (final file in files) {
        try {
          final upload = await ApiService.uploadMedia(file);
          if (!upload.success) {
            lastError = upload.message;
            failCount++;
            continue;
          }
          final media = upload.payload;
          final path = media is Map ? media['path'] as String? : null;
          if (path == null || path.isEmpty) {
            lastError = 'Server belum mengembalikan path file. Coba lagi ya.';
            failCount++;
            continue;
          }
          final stored = media is Map
              ? (media['stored_bytes'] as num?)?.toInt()
              : null;
          final original = media is Map
              ? (media['original_bytes'] as num?)?.toInt()
              : null;
          final size = stored ?? file.lengthSync();
          originalBytes += original ?? size;
          storedBytes += size;
          uploadedItems.add({
            'r2_key': path,
            'mime_type':
                (media is Map ? media['mime']?.toString() : null) ??
                'image/webp',
          });
        } catch (e) {
          lastError = errorMessage(e, fallback: 'Halaman gagal diunggah.');
          failCount++;
        }
      }

      if (uploadedItems.isNotEmpty) {
        for (var i = 0; i < uploadedItems.length; i += 20) {
          final chunk = uploadedItems.sublist(
            i,
            (i + 20) > uploadedItems.length ? uploadedItems.length : i + 20,
          );
          final syncRes = await ApiService.post(
            ApiEndpoints.authorEpisodeClassicUploadSlides(widget.episodeId),
            body: {'items': chunk},
          );
          if (syncRes.success) {
            successCount += chunk.length;
          } else {
            lastError = syncRes.message;
            failCount += chunk.length;
          }
        }
        if (successCount > 0) {
          await _fetchPages();
        }
      }
    } else {
      for (final file in files) {
        try {
          final upload = await ApiService.uploadMedia(file);
          if (!upload.success) {
            lastError = upload.message;
            failCount++;
            continue;
          }

          final media = upload.payload;
          final path = media is Map ? media['path'] as String? : null;
          if (path == null || path.isEmpty) {
            lastError = 'Server belum mengembalikan path file. Coba lagi ya.';
            failCount++;
            continue;
          }

          final stored = media is Map
              ? (media['stored_bytes'] as num?)?.toInt()
              : null;
          final original = media is Map
              ? (media['original_bytes'] as num?)?.toInt()
              : null;
          final size = stored ?? file.lengthSync();
          originalBytes += original ?? size;
          storedBytes += size;

          final pageResponse = await ApiService.post(
            ApiEndpoints.authorPages(widget.episodeId),
            body: {'image_path': path, 'file_size': size},
          );

          if (!pageResponse.success) {
            lastError = pageResponse.message;
            failCount++;
            continue;
          }

          final payload = pageResponse.payload;
          final page = payload is Map ? payload['page'] : null;
          if (page is! Map) {
            lastError =
                'Halaman tersimpan tapi datanya tidak terbaca. Muat ulang editor ya.';
            failCount++;
            continue;
          }

          setState(() {
            _pages.add(
              _PageItem(
                id: page['id'],
                imagePath: path,
                publicUrl: ApiService.getImageUrl(path),
                pageOrder: page['page_order'] ?? _pages.length + 1,
                fileSize: size,
              ),
            );
          });
          successCount++;
        } catch (e) {
          debugPrint('Upload error: $e');
          lastError = errorMessage(e, fallback: 'Halaman gagal diunggah.');
          failCount++;
        }
      }
    }

    ImageService.cleanupTemp(files);
    if (mounted) setState(() => _isUploading = false);

    if (mounted) {
      final total = successCount + failCount;
      final String detail;
      if (successCount > 0 &&
          originalBytes > storedBytes &&
          originalBytes > 0) {
        final saved = (100 * (originalBytes - storedBytes) / originalBytes)
            .round();
        detail =
            ' · dikompresi $saved% (${ImageService.formatFileSize(originalBytes)} → '
            '${ImageService.formatFileSize(storedBytes)})';
      } else {
        detail = '';
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            successCount > 0
                ? '$successCount/$total halaman terunggah$detail'
                : (lastError ??
                      'Gagal mengunggah halaman. Periksa koneksi lalu coba lagi.'),
          ),
          backgroundColor: successCount > 0 ? Colors.green : Colors.red,
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  Future<void> _deletePage(int index) async {
    final page = _pages[index];
    if (page.id == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Halaman?'),
        content: const Text(
          'Halaman ini dan file gambarnya ikut dihapus dari penyimpanan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      final response = await ApiService.delete(
        ApiEndpoints.authorPageDelete(page.id!),
      );
      if (!mounted) return;
      if (response.success) {
        setState(() {
          _pages.removeAt(index);
          for (int i = 0; i < _pages.length; i++) {
            _pages[i].pageOrder = i + 1;
          }
        });
        await _syncReorder();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              response.message.isNotEmpty
                  ? response.message
                  : 'Gagal menghapus halaman',
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Terjadi kesalahan saat menghapus halaman'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  String _aiAccount() {
    try {
      return context.read<AuthProvider>().user?['id']?.toString() ?? 'guest';
    } catch (_) {
      return 'preview';
    }
  }

  String _aiSnapshot() => jsonEncode([
    for (final page in _pages)
      {'id': page.id, 'path': page.imagePath, 'order': page.pageOrder},
  ]);
  Future<void> _openAi() async {
    if (_isLoading ||
        _isUploading ||
        _isSaving ||
        (_resolvedSeriesId ?? 0) <= 0) {
      return;
    }
    final account = _aiAccount();
    var snapshot = _aiSnapshot();
    setState(() => _isSaving = true);
    final saved = await _syncReorder();
    if (!mounted) return;
    setState(() => _isSaving = false);
    bool current() =>
        mounted &&
        _aiAccount() == account &&
        _aiSnapshot() == snapshot &&
        !_isUploading &&
        !_isSaving;
    if (!saved) {
      if (_aiAccount() == account) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Urutan halaman belum tersimpan. Coba simpan lagi sebelum membuka AI.',
            ),
          ),
        );
      }
      return;
    }
    if (!current()) return;
    await AiStoryPartnerSheet.show(
      context,
      seriesId: _resolvedSeriesId!,
      episodeId: widget.episodeId,
      isCanvasCurrent: current,
      sourceOnly: true,
      onOpenStudio: () {
        if (!mounted || !current()) return;
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => ClassicStudioScreen(
              seriesId: _resolvedSeriesId!,
              episodeId: widget.episodeId,
              episodeTitle: widget.episodeTitle,
            ),
          ),
        );
      },
      onDraftChanged: (_) async {
        if (!current()) return false;
        final response = await ApiService.get(
          ApiEndpoints.authorPages(widget.episodeId),
          forceRefresh: true,
        );
        if (!current() || !response.success || response.payload is! List) {
          return false;
        }
        setState(() {
          _pages.clear();
          for (final raw in response.payload as List) {
            if (raw is! Map) continue;
            _pages.add(
              _PageItem(
                id: raw['id'],
                imagePath: '${raw['image_path'] ?? ''}',
                publicUrl: ApiService.getImageUrl(raw['image_path']),
                pageOrder: raw['page_order'] ?? _pages.length + 1,
                fileSize: raw['file_size'] ?? 0,
              ),
            );
          }
          snapshot = _aiSnapshot();
          _syncedPageSnapshot = snapshot;
        });
        return true;
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: theme.iconTheme.color),
          onPressed: () => Navigator.pop(context),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Page Editor',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 18,
                color: theme.textTheme.titleLarge?.color,
              ),
            ),
            Text(
              widget.episodeTitle,
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey[400],
                fontWeight: FontWeight.normal,
              ),
            ),
          ],
        ),
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
        actions: [
          IconButton(
            tooltip: 'Pelajari episode foto dengan AI',
            onPressed: _isLoading || _isUploading || _isSaving ? null : _openAi,
            icon: const Icon(Icons.psychology_outlined),
          ),
          if (_isUploading)
            const Padding(
              padding: EdgeInsets.all(16),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else ...[
            if (_isClassicSeries &&
                (_resolvedSeriesId ?? widget.seriesId ?? 0) > 0)
              IconButton(
                icon: const Icon(Icons.auto_awesome_outlined),
                tooltip: 'Buka Studio Classic',
                onPressed: () {
                  Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ClassicStudioScreen(
                        seriesId: _resolvedSeriesId ?? widget.seriesId!,
                        episodeId: widget.episodeId,
                        episodeTitle: widget.episodeTitle,
                      ),
                    ),
                  );
                },
              ),
            IconButton(
              icon: const Icon(Icons.add_photo_alternate_outlined),
              onPressed: _addPages,
              tooltip: 'Tambah halaman',
            ),
          ],
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.error_outline, size: 48, color: Colors.red[300]),
                  const SizedBox(height: 16),
                  Text(
                    _errorMessage!,
                    style: TextStyle(color: Colors.grey[700]),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: _fetchPages,
                    child: const Text('Coba lagi'),
                  ),
                ],
              ),
            )
          : _pages.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.image_outlined, size: 60, color: Colors.grey[300]),
                  const SizedBox(height: 16),
                  const Text('Belum ada halaman'),
                  const SizedBox(height: 8),
                  Text(
                    'Tap + untuk menambah halaman. Ukuran dan resolusi dirapikan otomatis',
                    style: TextStyle(fontSize: 12, color: Colors.grey[500]),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: _addPages,
                    icon: const Icon(Icons.add),
                    label: const Text('Upload Halaman'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: theme.primaryColor,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ],
              ),
            )
          : ReorderableListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _pages.length,
              onReorder: _onReorder,
              itemBuilder: (context, i) {
                final page = _pages[i];
                return Card(
                  key: ValueKey('page_${page.id ?? i}'),
                  margin: const EdgeInsets.only(bottom: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: ListTile(
                    leading: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.network(
                        page.publicUrl,
                        width: 50,
                        height: 70,
                        fit: BoxFit.cover,
                        errorBuilder: (_, e, st) => Container(
                          width: 50,
                          height: 70,
                          color: Colors.grey[200],
                          child: const Icon(Icons.broken_image, size: 20),
                        ),
                      ),
                    ),
                    title: Text(
                      'Halaman ${page.pageOrder}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                    subtitle: Text(
                      ImageService.formatFileSize(page.fileSize),
                      style: TextStyle(fontSize: 11, color: Colors.grey[500]),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.drag_handle,
                          color: Colors.grey[400],
                          size: 20,
                        ),
                        IconButton(
                          icon: Icon(
                            Icons.delete_outline,
                            size: 18,
                            color: Colors.red[400],
                          ),
                          onPressed: () => _deletePage(i),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // ─── Music Upload Section ───
              _buildMusicSection(theme),
              const SizedBox(height: 12),
              // ─── Save Button ───
              ElevatedButton.icon(
                icon: _isSaving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.check_circle_outline),
                label: Text(
                  _isSaving ? 'Menyimpan...' : 'Selesai & Simpan',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
                onPressed: _isSaving ? null : _saveAll,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Menyimpan perubahan yang belum tersinkron: urutan halaman dan judul musik.
  /// Metadata halaman diunggah per file, jadi tombol ini tidak mengunggah ulang.
  Future<void> _saveAll() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    try {
      if (!await _syncReorder()) {
        throw Exception('Urutan halaman gagal disimpan.');
      }

      final musicTitle = _musicTitleCtrl.text.trim();
      final hasMusic =
          _existingMusicPath != null && _existingMusicPath!.isNotEmpty;
      if (hasMusic &&
          musicTitle.isNotEmpty &&
          musicTitle != _existingMusicTitle) {
        final response = await ApiService.patch(
          ApiEndpoints.authorEpisodeUpdate(widget.episodeId),
          body: {'music_title': musicTitle},
        );
        if (!response.success) {
          throw Exception(response.message);
        }
        _existingMusicTitle = musicTitle;
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Perubahan berhasil disimpan'),
          backgroundColor: Colors.green,
        ),
      );
      Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              errorMessage(
                e,
                fallback: 'Gagal menyimpan perubahan. Coba lagi ya.',
              ),
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _onReorder(int oldIndex, int newIndex) {
    setState(() {
      if (newIndex > oldIndex) newIndex--;
      final item = _pages.removeAt(oldIndex);
      _pages.insert(newIndex, item);

      // Update local page_order
      for (int i = 0; i < _pages.length; i++) {
        _pages[i].pageOrder = i + 1;
      }
    });

    // Sync reorder to backend
    _syncReorder();
  }

  Future<bool> _syncReorder() async {
    while (_reorderInFlight != null) {
      if (!await _reorderInFlight!) return false;
    }
    final snapshot = _aiSnapshot();
    if (_pages.isEmpty || snapshot == _syncedPageSnapshot) return true;
    final request = _sendPageOrder(
      _pages.map((p) => {'id': p.id, 'order': p.pageOrder}).toList(),
      snapshot,
      _aiAccount(),
    );
    _reorderInFlight = request;
    try {
      return await request;
    } finally {
      if (identical(_reorderInFlight, request)) _reorderInFlight = null;
    }
  }

  Future<bool> _sendPageOrder(
    List<Map<String, dynamic>> pages,
    String snapshot,
    String account,
  ) async {
    try {
      final response = await ApiService.patch(
        ApiEndpoints.authorPageReorder(widget.episodeId),
        body: {'pages': pages},
      );
      if (!response.success) {
        debugPrint('Reorder sync failed: ${response.message}');
      } else if (mounted && _aiAccount() == account) {
        _syncedPageSnapshot = snapshot;
      }
      return response.success;
    } catch (e) {
      debugPrint('Reorder sync error: $e');
      return false;
    }
  }

  // ─── Music Methods ───

  Future<void> _fetchEpisodeData() async {
    try {
      final response = await ApiService.get(
        ApiEndpoints.authorEpisodeUpdate(widget.episodeId),
      );
      if (response.success && response.payload != null) {
        final ep = response.payload;
        if (mounted) {
          setState(() {
            _existingMusicPath = ep['music_path'];
            _existingMusicTitle = ep['music_title'];
            _musicTitleCtrl.text = _existingMusicTitle ?? '';
            if (ep['series_id'] is num) {
              _resolvedSeriesId ??= (ep['series_id'] as num).toInt();
            }
            if (ep['au_type'] != null) {
              _isClassicSeries =
                  ep['au_type'].toString().toLowerCase() == 'classic';
            }
          });
        }
      }
    } catch (_) {}
  }

  /// Copy batas musik, memakai angka live dari /uploads/limits.
  Widget _buildMusicSection(ThemeData theme) => EpisodeMusicPicker(
    episodeId: widget.episodeId,
    initialPath: _existingMusicPath,
    initialTitle: _existingMusicTitle,
    onSaved: (path, title) {
      setState(() {
        _existingMusicPath = path;
        _existingMusicTitle = title;
        _musicTitleCtrl.text = title;
      });
    },
  );
}

// ─── Data Model ───
class _PageItem {
  int? id;
  String imagePath;
  String publicUrl;
  int pageOrder;
  int fileSize;

  _PageItem({
    this.id,
    required this.imagePath,
    required this.publicUrl,
    required this.pageOrder,
    this.fileSize = 0,
  });
}

// ─── Preview Screen (horizontal swipe) ───
class PreviewScreen extends StatefulWidget {
  final String title;
  final List<String> pages;

  const PreviewScreen({super.key, required this.title, required this.pages});

  @override
  State<PreviewScreen> createState() => PreviewScreenState();
}

class PreviewScreenState extends State<PreviewScreen> {
  final PageController _controller = PageController();
  int _currentPage = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            // Horizontal page reader
            PageView.builder(
              controller: _controller,
              itemCount: widget.pages.length,
              onPageChanged: (i) => setState(() => _currentPage = i),
              itemBuilder: (_, i) => InteractiveViewer(
                child: Center(
                  child: Image.network(
                    widget.pages[i],
                    fit: BoxFit.contain,
                    loadingBuilder: (_, child, progress) {
                      if (progress == null) return child;
                      return Center(
                        child: CircularProgressIndicator(
                          value: progress.expectedTotalBytes != null
                              ? progress.cumulativeBytesLoaded /
                                    progress.expectedTotalBytes!
                              : null,
                          color: Colors.white54,
                        ),
                      );
                    },
                    errorBuilder: (_, e, st) => Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.broken_image,
                          color: Colors.white54,
                          size: 48,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Gagal memuat gambar',
                          style: TextStyle(color: Colors.grey[500]),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // PREVIEW watermark
            Positioned(
              top: 8,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.orange.withAlpha(180),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'PREVIEW MODE',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
              ),
            ),

            // Back button
            Positioned(
              top: 8,
              left: 8,
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white),
                onPressed: () => Navigator.pop(context),
              ),
            ),

            // Page counter
            Positioned(
              bottom: 20,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '${_currentPage + 1} / ${widget.pages.length}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
