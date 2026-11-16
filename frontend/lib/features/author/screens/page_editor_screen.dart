// page_editor_screen.dart
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/image_service.dart';
import '../../../core/services/upload_limits.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/utils/user_message.dart';
import 'classic_studio_screen.dart';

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
  String? _errorMessage;
  int? _resolvedSeriesId;
  late bool _isClassicSeries;

  // Music state
  String? _existingMusicPath;
  String? _existingMusicTitle;
  final TextEditingController _musicTitleCtrl = TextEditingController();
  bool _isUploadingMusic = false;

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
    setState(() => _isLoading = true);
    try {
      final response = await ApiService.get(ApiEndpoints.authorPages(widget.episodeId));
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
          });
        }
      }
      setState(() {
        _isLoading = false;
        _errorMessage = null;
      });
    } catch (e) {
      setState(() {
        _errorMessage = errorMessage(e, fallback: 'Gagal memuat halaman. Coba lagi ya.');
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
            content: Text('Maksimal ${limits.maxPagesPerEpisode} halaman per episode'),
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
          final stored = media is Map ? (media['stored_bytes'] as num?)?.toInt() : null;
          final original = media is Map ? (media['original_bytes'] as num?)?.toInt() : null;
          final size = stored ?? file.lengthSync();
          originalBytes += original ?? size;
          storedBytes += size;
          uploadedItems.add({
            'r2_key': path,
            'mime_type': (media is Map ? media['mime']?.toString() : null) ?? 'image/webp',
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

          final stored = media is Map ? (media['stored_bytes'] as num?)?.toInt() : null;
          final original = media is Map ? (media['original_bytes'] as num?)?.toInt() : null;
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
            lastError = 'Halaman tersimpan tapi datanya tidak terbaca. Muat ulang editor ya.';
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
      if (successCount > 0 && originalBytes > storedBytes && originalBytes > 0) {
        final saved = (100 * (originalBytes - storedBytes) / originalBytes).round();
        detail = ' · dikompresi $saved% (${ImageService.formatFileSize(originalBytes)} → '
            '${ImageService.formatFileSize(storedBytes)})';
      } else {
        detail = '';
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            successCount > 0
                ? '$successCount/$total halaman terunggah$detail'
                : (lastError ?? 'Gagal mengunggah halaman. Periksa koneksi lalu coba lagi.'),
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
        content: const Text('Halaman ini dan file gambarnya ikut dihapus dari penyimpanan.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      final response = await ApiService.delete(ApiEndpoints.authorPageDelete(page.id!));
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
              response.message.isNotEmpty ? response.message : 'Gagal menghapus halaman',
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
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: theme.textTheme.titleLarge?.color),
            ),
            Text(
              widget.episodeTitle,
              style: TextStyle(fontSize: 12, color: Colors.grey[400], fontWeight: FontWeight.normal),
            ),
          ],
        ),
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
        actions: [
          if (_isUploading)
            const Padding(
              padding: EdgeInsets.all(16),
              child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else ...[
            if (_isClassicSeries && (_resolvedSeriesId ?? widget.seriesId ?? 0) > 0)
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
                  Text(_errorMessage!, style: TextStyle(color: Colors.grey[700])),
                  const SizedBox(height: 16),
                  ElevatedButton(onPressed: _fetchPages, child: const Text('Coba Lagi')),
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
                    style: ElevatedButton.styleFrom(backgroundColor: theme.primaryColor, foregroundColor: Colors.white),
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
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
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
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                    ),
                    subtitle: Text(
                      ImageService.formatFileSize(page.fileSize),
                      style: TextStyle(fontSize: 11, color: Colors.grey[500]),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.drag_handle, color: Colors.grey[400], size: 20),
                        IconButton(
                          icon: Icon(Icons.delete_outline, size: 18, color: Colors.red[400]),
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
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.check_circle_outline),
                label: Text(
                  _isSaving ? 'Menyimpan...' : 'Selesai & Simpan',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 52),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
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
      final hasMusic = _existingMusicPath != null && _existingMusicPath!.isNotEmpty;
      if (hasMusic && musicTitle.isNotEmpty && musicTitle != _existingMusicTitle) {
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
        const SnackBar(content: Text('Perubahan berhasil disimpan'), backgroundColor: Colors.green),
      );
      Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(errorMessage(e, fallback: 'Gagal menyimpan perubahan. Coba lagi ya.')), backgroundColor: Colors.red),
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
    if (_pages.isEmpty) return true;
    try {
      final response = await ApiService.patch(
        ApiEndpoints.authorPageReorder(widget.episodeId),
        body: {
          'pages': _pages.map((p) => {'id': p.id, 'order': p.pageOrder}).toList(),
        },
      );
      if (!response.success) debugPrint('Reorder sync failed: ${response.message}');
      return response.success;
    } catch (e) {
      debugPrint('Reorder sync error: $e');
      return false;
    }
  }

  // ─── Music Methods ───

  Future<void> _fetchEpisodeData() async {
    try {
      final response = await ApiService.get(ApiEndpoints.authorEpisodeUpdate(widget.episodeId));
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
              _isClassicSeries = ep['au_type'].toString().toLowerCase() == 'classic';
            }
          });
        }
      }
    } catch (_) {}
  }

  /// Copy batas musik, memakai angka live dari /uploads/limits.
  String _musicLimitHint(UploadLimits limits) {
    final parts = <String>[
      'Maks ${ImageService.formatFileSize(limits.maxAudioBytes)}',
      limits.audioFormats.map((ext) => '.$ext').join(', '),
    ];
    if (limits.audioTranscodeReady) {
      parts.add('server mengecilkan ke ${limits.audioBitrateKbps} kbps, durasi maks ${limits.audioMaxSeconds}s');
    } else {
      parts.add('server tidak men-transcode, siapkan file yang sudah kecil');
    }
    return parts.join(' · ');
  }

  Future<void> _uploadMusic() async {
    final limits = await UploadLimits.refresh();

    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: limits.acceptedExtensions(audio: true),
    );
    if (result == null || result.files.isEmpty) return;

    final pickedFile = result.files.first;
    if (pickedFile.path == null) return;

    final file = File(pickedFile.path!);
    final fileSize = file.lengthSync();

    // Batas angka-angkanya milik admin dan dibaca dari server, bukan
    // konstanta "10MB" yang dulu dobel di dua tempat.
    if (!limits.canSend(true, fileSize)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'File terlalu besar. Maks ${ImageService.formatFileSize(limits.ingestAudioBytes)} '
              '(hasil akhir ${ImageService.formatFileSize(limits.maxAudioBytes)} setelah dikompresi).',
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    setState(() => _isUploadingMusic = true);

    try {
      final fileName = pickedFile.name;
      debugPrint('Uploading music: $fileName');

      // 1. Backend sniff + batasi + transcode, lalu tulis ke R2.
      final upload = await ApiService.uploadMedia(file);
      if (!upload.success) {
        throw Exception(upload.message);
      }

      final media = upload.payload;
      final path = media is Map ? media['path'] as String? : null;
      if (path == null || path.isEmpty) {
        throw Exception('Server belum mengembalikan path musik. Coba lagi ya.');
      }

      final stored = media is Map ? (media['stored_bytes'] as num?)?.toInt() : null;
      final original = media is Map ? (media['original_bytes'] as num?)?.toInt() : null;
      if (stored != null && original != null && stored < original) {
        final saved = (100 * (original - stored) / original).round();
        debugPrint('Musik dikompresi $saved% (${ImageService.formatFileSize(original)} → '
            '${ImageService.formatFileSize(stored)})');
      }

      // 2. Update episode dengan musik metadata
      final title = _musicTitleCtrl.text.isNotEmpty ? _musicTitleCtrl.text : fileName.replaceAll(RegExp(r'\.[A-Za-z0-9]+$'), '');

      final updateResponse = await ApiService.patch(
        ApiEndpoints.authorEpisodeUpdate(widget.episodeId),
        body: {'music_path': path, 'music_title': title},
      );

      if (updateResponse.success) {
        setState(() {
          _existingMusicPath = path;
          _existingMusicTitle = title;
          _musicTitleCtrl.text = title;
        });

        debugPrint('Music metadata saved');

        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Musik berhasil diupload!'), backgroundColor: Colors.green));
        }
      } else {
        throw Exception(updateResponse.message);
      }
    } catch (e) {
      debugPrint('Music upload error: $e');
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(errorMessage(e, fallback: 'Gagal mengunggah musik. Coba lagi ya.')), backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) setState(() => _isUploadingMusic = false);
    }
  }

  Future<void> _deleteMusic() async {
    try {
      final response = await ApiService.patch(
        ApiEndpoints.authorEpisodeUpdate(widget.episodeId),
        body: {'music_path': '', 'music_title': ''},
      );
      if (response.success) {
        setState(() {
          _existingMusicPath = null;
          _existingMusicTitle = null;
          _musicTitleCtrl.clear();
        });
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Musik berhasil dihapus'), backgroundColor: Colors.orange));
        }
      }
    } catch (_) {}
  }

  Widget _buildMusicSection(ThemeData theme) {
    final hasMusic = _existingMusicPath != null && _existingMusicPath!.isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.withAlpha(30)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.music_note_rounded,
                size: 18,
                color: theme.primaryColor,
              ),
              const SizedBox(width: 6),
              Text(
                'Background Music',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: theme.textTheme.bodyLarge?.color),
              ),
              const Spacer(),
              Text('Opsional', style: TextStyle(fontSize: 11, color: Colors.grey[500])),
            ],
          ),
          const SizedBox(height: 10),
          if (hasMusic) ...[
            // Existing music display
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: Colors.green.withAlpha(20), borderRadius: BorderRadius.circular(8)),
              child: Row(
                children: [
                  const Icon(Icons.audiotrack, size: 16, color: Colors.green),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _existingMusicTitle ?? 'Music',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  GestureDetector(
                    onTap: _deleteMusic,
                    child: Icon(Icons.delete_outline, size: 18, color: Colors.red[400]),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            // Title edit field
            TextField(
              controller: _musicTitleCtrl,
              style: const TextStyle(fontSize: 13),
              decoration: InputDecoration(
                hintText: 'Judul musik (opsional)',
                hintStyle: TextStyle(fontSize: 13, color: Colors.grey[500]),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: Colors.grey.withAlpha(50)),
                ),
              ),
              onSubmitted: (val) {
                if (val.isNotEmpty) {
                  ApiService.patch(ApiEndpoints.authorEpisodeUpdate(widget.episodeId), body: {'music_title': val});
                }
              },
            ),
          ] else ...[
            // Upload button
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _isUploadingMusic ? null : _uploadMusic,
                icon: _isUploadingMusic
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.upload_file, size: 18),
                label: Text(_isUploadingMusic ? 'Uploading...' : 'Upload Musik', style: const TextStyle(fontSize: 13)),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
            ),
            const SizedBox(height: 4),
            // Batas + format ditampilkan apa adanya dari server supaya penulis
            // tidak ditebus angka yang ternyata berbeda dengan validasi backend.
            Text(_musicLimitHint(UploadLimits.current), style: TextStyle(fontSize: 10, color: Colors.grey[500])),
          ],
        ],
      ),
    );
  }
}

// ─── Data Model ───
class _PageItem {
  int? id;
  String imagePath;
  String publicUrl;
  int pageOrder;
  int fileSize;

  _PageItem({this.id, required this.imagePath, required this.publicUrl, required this.pageOrder, this.fileSize = 0});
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
                              ? progress.cumulativeBytesLoaded / progress.expectedTotalBytes!
                              : null,
                          color: Colors.white54,
                        ),
                      );
                    },
                    errorBuilder: (_, e, st) => Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.broken_image, color: Colors.white54, size: 48),
                        const SizedBox(height: 8),
                        Text('Gagal memuat gambar', style: TextStyle(color: Colors.grey[500])),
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
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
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
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)),
                  child: Text(
                    '${_currentPage + 1} / ${widget.pages.length}',
                    style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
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
