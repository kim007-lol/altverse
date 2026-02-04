import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/services/api_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/pop_panel.dart';
import 'series_detail_screen.dart';

class CollectionsScreen extends StatefulWidget {
  const CollectionsScreen({super.key});

  @override
  State<CollectionsScreen> createState() => _CollectionsScreenState();
}

class _CollectionsScreenState extends State<CollectionsScreen> {
  List<dynamic> _collections = [];
  bool _isLoading = true;
  bool _hasError = false;

  List<dynamic>? _collectionRows(dynamic payload) {
    final rows = payload is Map ? payload['data'] : payload;
    return rows is List ? List<dynamic>.from(rows) : null;
  }

  int? _asInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v?.toString() ?? '');
  }

  @override
  void initState() {
    super.initState();
    final cached = ApiService.getCached(ApiEndpoints.collections);
    final cachedRows = cached?.success == true ? _collectionRows(cached!.payload) : null;
    if (cachedRows != null) {
      _collections = cachedRows;
      _isLoading = false;
    }
    _fetchCollections();
  }

  Future<void> _fetchCollections() async {
    if (_collections.isEmpty && mounted) {
      setState(() {
        _isLoading = true;
        _hasError = false;
      });
    }
    try {
      final res = await ApiService.get(ApiEndpoints.collections, forceRefresh: true);
      if (!mounted) return;
      final rows = res.success ? _collectionRows(res.payload) : null;
      setState(() {
        _hasError = rows == null;
        if (rows != null) _collections = rows;
      });
    } catch (_) {
      if (mounted) setState(() => _hasError = true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _createCollection() async {
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final tokens = AppTheme.tokensOf(context);
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final s = ctx.strings;
        return AlertDialog(
          backgroundColor: tokens.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(tokens.cardRadius + 2),
            side: BorderSide(color: tokens.border, width: tokens.borderWidth),
          ),
          title: Text(
            s.createCollectionTitle,
            style: TextStyle(
              fontFamily: tokens.displayFamily,
              fontWeight: FontWeight.w800,
              color: tokens.textPrimary,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                autofocus: true,
                style: TextStyle(color: tokens.textPrimary),
                decoration: InputDecoration(
                  labelText: s.tr('Folder Name', 'Nama Folder'),
                  hintText: s.tr('e.g., Favorite Romance', 'Cth: Favorit Romantis'),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: descCtrl,
                style: TextStyle(color: tokens.textPrimary),
                decoration: InputDecoration(
                  labelText: s.tr('Description (optional)', 'Deskripsi (opsional)'),
                ),
                maxLines: 2,
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(s.cancel)),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(s.tr('Create', 'Buat')),
            ),
          ],
        );
      },
    );

    if (result != true || nameCtrl.text.trim().isEmpty) return;

    final s = AppStrings.current;
    try {
      final res = await ApiService.post(ApiEndpoints.collections, body: {
        'name': nameCtrl.text.trim(),
        'description': descCtrl.text.trim(),
      });
      if (res.success) {
        await _fetchCollections();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(s.tr('Folder created!', 'Folder berhasil dibuat!'))),
          );
        }
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              res.message.isNotEmpty
                  ? res.message
                  : s.tr('Failed to create folder', 'Gagal membuat folder'),
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(s.tr('Failed: $e', 'Gagal: $e')), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _renameCollection(Map col) async {
    final colId = _asInt(col['id']);
    if (colId == null) return;
    final nameCtrl = TextEditingController(text: col['name']?.toString() ?? '');
    final descCtrl = TextEditingController(text: col['description']?.toString() ?? '');
    final tokens = AppTheme.tokensOf(context);
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final s = ctx.strings;
        return AlertDialog(
          backgroundColor: tokens.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(tokens.cardRadius + 2),
            side: BorderSide(color: tokens.border, width: tokens.borderWidth),
          ),
          title: Text(
            s.tr('Rename Folder', 'Ubah Nama Folder'),
            style: TextStyle(
              fontFamily: tokens.displayFamily,
              fontWeight: FontWeight.w800,
              color: tokens.textPrimary,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                autofocus: true,
                style: TextStyle(color: tokens.textPrimary),
                decoration: InputDecoration(
                  labelText: s.tr('Folder Name', 'Nama Folder'),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: descCtrl,
                style: TextStyle(color: tokens.textPrimary),
                decoration: InputDecoration(
                  labelText: s.tr('Description (optional)', 'Deskripsi (opsional)'),
                ),
                maxLines: 2,
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(s.cancel)),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(s.tr('Save', 'Simpan')),
            ),
          ],
        );
      },
    );

    if (result != true || nameCtrl.text.trim().isEmpty) return;

    final s = AppStrings.current;
    try {
      final res = await ApiService.put(ApiEndpoints.collectionDetail(colId), body: {
        'name': nameCtrl.text.trim(),
        'description': descCtrl.text.trim(),
      });
      if (res.success) {
        await _fetchCollections();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(s.tr('Folder renamed!', 'Nama folder diperbarui!'))),
          );
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(s.tr('Failed to rename folder', 'Gagal mengubah nama folder')),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _deleteCollection(int id) async {
    final tokens = AppTheme.tokensOf(context);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final s = ctx.strings;
        return AlertDialog(
          backgroundColor: tokens.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(tokens.cardRadius + 2),
            side: BorderSide(color: tokens.border, width: tokens.borderWidth),
          ),
          title: Text(
            s.tr('Delete Folder?', 'Hapus Folder?'),
            style: TextStyle(
              fontFamily: tokens.displayFamily,
              fontWeight: FontWeight.w800,
              color: tokens.textPrimary,
            ),
          ),
          content: Text(
            s.tr(
              'This folder will be permanently deleted. Stories inside will remain available on AltVerse.',
              'Folder ini akan dihapus permanen. Cerita di dalamnya tidak terhapus dari AltVerse.',
            ),
            style: TextStyle(color: tokens.textSecondary),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(s.cancel)),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              child: Text(s.delete),
            ),
          ],
        );
      },
    );
    if (confirm != true) return;

    try {
      final res = await ApiService.delete(ApiEndpoints.collectionDetail(id));
      await _fetchCollections();
      if (mounted && res.success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppStrings.current.tr('Folder deleted', 'Folder dihapus'))),
        );
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final s = context.strings;

    if (_isLoading) {
      return Center(child: CircularProgressIndicator(color: tokens.accent));
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                s.tr('My Folders', 'Folder Saya'),
                style: TextStyle(
                  fontFamily: tokens.displayFamily,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: tokens.textPrimary,
                ),
              ),
              PopButton(
                text: s.tr('New Folder', 'Buat Folder'),
                icon: Icons.create_new_folder_outlined,
                height: 36,
                fontSize: 12,
                isFullWidth: false,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                onPressed: _createCollection,
              ),
            ],
          ),
        ),
        Expanded(
          child: _hasError
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        s.tr('Unable to load folders.', 'Folder belum dapat dimuat.'),
                        style: TextStyle(color: tokens.textSecondary),
                      ),
                      const SizedBox(height: 12),
                      PopButton(
                        text: s.retry,
                        height: 40,
                        isFullWidth: false,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        onPressed: _fetchCollections,
                      ),
                    ],
                  ),
                )
              : _collections.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: PopPanel(
                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
                          shadowOffset: const Offset(3, 3),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 64,
                                height: 64,
                                decoration: BoxDecoration(
                                  color: tokens.surfaceSecondary,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: tokens.border,
                                    width: tokens.borderWidth,
                                  ),
                                ),
                                child: Icon(
                                  Icons.folder_open_rounded,
                                  size: 32,
                                  color: tokens.accent,
                                ),
                              ),
                              const SizedBox(height: 14),
                              Text(
                                s.tr('No folders yet', 'Belum ada folder'),
                                style: TextStyle(
                                  fontFamily: tokens.displayFamily,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: tokens.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                s.tr(
                                  'Create folders to neatly organize your favorite AU stories!',
                                  'Buat folder untuk mengelompokkan cerita AU favoritmu dengan rapi!',
                                ),
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 12.5, color: tokens.textSecondary),
                              ),
                              const SizedBox(height: 16),
                              PopButton(
                                text: s.tr('Create Folder', 'Buat Folder'),
                                icon: Icons.add_rounded,
                                height: 42,
                                isFullWidth: false,
                                padding: const EdgeInsets.symmetric(horizontal: 18),
                                onPressed: _createCollection,
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      color: tokens.accent,
                      onRefresh: _fetchCollections,
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                        itemCount: _collections.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (ctx, i) {
                          final col = _collections[i] as Map;
                          final colId = _asInt(col['id']) ?? 0;
                          final seriesCount =
                              (col['series'] as List?)?.length ?? _asInt(col['series_count']) ?? 0;
                          final coverUrl = col['cover_url'] != null &&
                                  col['cover_url'].toString().trim().isNotEmpty
                              ? ApiService.getImageUrl(col['cover_url'].toString())
                              : null;
                          final desc = col['description']?.toString().trim() ?? '';

                          return PopPanel(
                            onTap: () async {
                              await Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => CollectionDetailScreen(
                                    collectionId: colId,
                                    collectionName:
                                        col['name']?.toString() ?? s.collectionsTitle,
                                    collectionDescription: desc,
                                  ),
                                ),
                              );
                              _fetchCollections();
                            },
                            padding: const EdgeInsets.all(12),
                            shadowOffset: const Offset(3, 3),
                            borderRadius: tokens.cardRadius,
                            child: Row(
                              children: [
                                // Folder Cover Preview
                                Container(
                                  width: 54,
                                  height: 68,
                                  decoration: BoxDecoration(
                                    color: tokens.surfaceAlt,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: tokens.border, width: 1.4),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: coverUrl != null
                                      ? Image.network(
                                          coverUrl,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, _, _) => Icon(
                                            Icons.collections_bookmark_rounded,
                                            color: tokens.accent,
                                            size: 24,
                                          ),
                                        )
                                      : Icon(
                                          Icons.collections_bookmark_rounded,
                                          color: tokens.accent,
                                          size: 24,
                                        ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        col['name']?.toString() ??
                                            s.tr('Untitled', 'Tanpa Judul'),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontFamily: tokens.displayFamily,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 15,
                                          color: tokens.textPrimary,
                                        ),
                                      ),
                                      if (desc.isNotEmpty) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          desc,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: tokens.textSecondary,
                                          ),
                                        ),
                                      ],
                                      const SizedBox(height: 5),
                                      PopTag(
                                        label: s.tr('$seriesCount stories', '$seriesCount cerita'),
                                        fontSize: 9.5,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  icon: Icon(
                                    Icons.edit_outlined,
                                    color: tokens.textSecondary,
                                    size: 19,
                                  ),
                                  tooltip: s.tr('Rename', 'Ubah Nama'),
                                  onPressed: () => _renameCollection(col),
                                ),
                                IconButton(
                                  icon: Icon(
                                    Icons.delete_outline_rounded,
                                    color: Colors.red[400],
                                    size: 19,
                                  ),
                                  tooltip: s.delete,
                                  onPressed: () => _deleteCollection(colId),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════
// Collection Detail Screen (with Rename + Add Series Picker)
// ═══════════════════════════════════════════
class CollectionDetailScreen extends StatefulWidget {
  final int collectionId;
  final String collectionName;
  final String collectionDescription;

  const CollectionDetailScreen({
    super.key,
    required this.collectionId,
    required this.collectionName,
    this.collectionDescription = '',
  });

  @override
  State<CollectionDetailScreen> createState() => _CollectionDetailScreenState();
}

class _CollectionDetailScreenState extends State<CollectionDetailScreen> {
  Map<String, dynamic>? _collection;
  late String _name;
  late String _description;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _name = widget.collectionName;
    _description = widget.collectionDescription;
    _fetchDetail();
  }

  int? _asInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v?.toString() ?? '');
  }

  Future<void> _fetchDetail() async {
    setState(() => _isLoading = true);
    try {
      final res = await ApiService.get(
        ApiEndpoints.collectionDetail(widget.collectionId),
        forceRefresh: true,
      );
      if (res.success && mounted && res.payload is Map) {
        final map = Map<String, dynamic>.from(res.payload as Map);
        setState(() {
          _collection = map;
          if (map['name'] != null && map['name'].toString().trim().isNotEmpty) {
            _name = map['name'].toString().trim();
          }
          _description = map['description']?.toString().trim() ?? _description;
        });
      }
    } catch (_) {}
    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _renameFolder() async {
    final nameCtrl = TextEditingController(text: _name);
    final descCtrl = TextEditingController(text: _description);
    final tokens = AppTheme.tokensOf(context);
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final s = ctx.strings;
        return AlertDialog(
          backgroundColor: tokens.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(tokens.cardRadius + 2),
            side: BorderSide(color: tokens.border, width: tokens.borderWidth),
          ),
          title: Text(
            s.tr('Rename Folder', 'Ubah Nama Folder'),
            style: TextStyle(
              fontFamily: tokens.displayFamily,
              fontWeight: FontWeight.w800,
              color: tokens.textPrimary,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                autofocus: true,
                style: TextStyle(color: tokens.textPrimary),
                decoration: InputDecoration(
                  labelText: s.tr('Folder Name', 'Nama Folder'),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: descCtrl,
                style: TextStyle(color: tokens.textPrimary),
                decoration: InputDecoration(
                  labelText: s.tr('Description (optional)', 'Deskripsi (opsional)'),
                ),
                maxLines: 2,
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(s.cancel)),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(s.tr('Save', 'Simpan')),
            ),
          ],
        );
      },
    );

    if (result != true || nameCtrl.text.trim().isEmpty) return;

    final res = await ApiService.put(ApiEndpoints.collectionDetail(widget.collectionId), body: {
      'name': nameCtrl.text.trim(),
      'description': descCtrl.text.trim(),
    });
    if (res.success && mounted) {
      setState(() {
        _name = nameCtrl.text.trim();
        _description = descCtrl.text.trim();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppStrings.current.tr('Folder renamed!', 'Nama folder diperbarui!')),
        ),
      );
    }
  }

  Future<void> _removeSeries(int seriesId) async {
    try {
      await ApiService.delete(ApiEndpoints.collectionRemoveSeries(widget.collectionId, seriesId));
      await _fetchDetail();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppStrings.current.tr('Series removed from folder', 'Cerita dihapus dari folder'),
            ),
          ),
        );
      }
    } catch (_) {}
  }

  Future<void> _openAddSeriesPicker() async {
    final existingIds = <int>{};
    final list = (_collection?['series'] as List?) ?? const [];
    for (final item in list) {
      if (item is Map) {
        final id = _asInt(item['id']);
        if (id != null) existingIds.add(id);
      }
    }
    final tokens = AppTheme.tokensOf(context);
    final added = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: tokens.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => _FolderSeriesPickerSheet(
        collectionId: widget.collectionId,
        existingSeriesIds: existingIds,
      ),
    );
    if (added == true) {
      await _fetchDetail();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final s = context.strings;

    return Scaffold(
      backgroundColor: tokens.background,
      appBar: AppBar(
        backgroundColor: tokens.background,
        foregroundColor: tokens.textPrimary,
        elevation: 0,
        title: Text(
          _name,
          style: TextStyle(
            fontFamily: tokens.displayFamily,
            fontWeight: FontWeight.w800,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: s.tr('Rename Folder', 'Ubah Nama Folder'),
            onPressed: _renameFolder,
          ),
          IconButton(
            icon: Icon(Icons.add_circle_outline_rounded, color: tokens.accent),
            tooltip: s.tr('Add Series', 'Tambah Cerita'),
            onPressed: _openAddSeriesPicker,
          ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: tokens.accent))
          : _collection == null
              ? Center(child: Text(s.tr('Folder not found', 'Folder tidak ditemukan')))
              : _buildBody(tokens, s),
    );
  }

  Widget _buildBody(AppThemeTokens tokens, AppStrings s) {
    final series = (_collection!['series'] as List?) ?? [];

    if (series.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: PopPanel(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 30),
            shadowOffset: const Offset(3, 3),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.library_books_outlined, size: 52, color: tokens.textSecondary),
                const SizedBox(height: 14),
                Text(
                  s.tr('This folder is empty', 'Folder ini masih kosong'),
                  style: TextStyle(
                    fontFamily: tokens.displayFamily,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: tokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  s.tr(
                    'Add stories from your bookmarks or search the catalog right here.',
                    'Tambahkan cerita dari bookmark atau cari katalog langsung dari sini.',
                  ),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12.5, color: tokens.textSecondary),
                ),
                const SizedBox(height: 16),
                PopButton(
                  text: s.tr('Add Series', 'Tambah Cerita'),
                  icon: Icons.add_rounded,
                  height: 42,
                  isFullWidth: false,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  onPressed: _openAddSeriesPicker,
                ),
              ],
            ),
          ),
        ),
      );
    }

    return RefreshIndicator(
      color: tokens.accent,
      onRefresh: _fetchDetail,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: series.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (ctx, i) {
          final item = series[i] as Map;
          final seriesId = _asInt(item['id']);
          final coverUrl =
              item['cover_url'] != null ? ApiService.getImageUrl(item['cover_url']) : null;
          final isModern = (item['au_type'] ?? 'classic').toString().toLowerCase() == 'modern';

          return PopPanel(
            onTap: seriesId == null
                ? null
                : () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => SeriesDetailScreen(seriesId: seriesId)),
                    ),
            padding: const EdgeInsets.all(10),
            shadowOffset: const Offset(2.5, 2.5),
            borderRadius: tokens.cardRadius,
            child: Row(
              children: [
                Container(
                  width: 56,
                  height: 76,
                  decoration: BoxDecoration(
                    color: tokens.surfaceAlt,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: tokens.border, width: 1.2),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: coverUrl != null
                      ? Image.network(
                          coverUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => _placeholder(tokens),
                        )
                      : _placeholder(tokens),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PopTag(
                        label: isModern ? 'AU MODERN' : 'AU CLASSIC',
                        fontSize: 8.5,
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        backgroundColor: isModern ? tokens.accent : tokens.surfaceAlt,
                        textColor: isModern ? AppTheme.onColor(tokens.accent) : tokens.textSecondary,
                      ),
                      const SizedBox(height: 5),
                      Text(
                        item['title']?.toString() ?? s.tr('Untitled', 'Tanpa Judul'),
                        style: TextStyle(
                          fontFamily: tokens.displayFamily,
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                          color: tokens.textPrimary,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                if (seriesId != null)
                  IconButton(
                    icon: const Icon(Icons.remove_circle_outline_rounded, color: Colors.red, size: 22),
                    tooltip: s.tr('Remove from folder', 'Hapus dari folder'),
                    onPressed: () => _removeSeries(seriesId),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _placeholder(AppThemeTokens tokens) => Container(
        color: tokens.surfaceAlt,
        child: Icon(Icons.auto_stories_rounded, color: tokens.textSecondary),
      );
}

class _FolderSeriesPickerSheet extends StatefulWidget {
  final int collectionId;
  final Set<int> existingSeriesIds;

  const _FolderSeriesPickerSheet({
    required this.collectionId,
    required this.existingSeriesIds,
  });

  @override
  State<_FolderSeriesPickerSheet> createState() => _FolderSeriesPickerSheetState();
}

class _FolderSeriesPickerSheetState extends State<_FolderSeriesPickerSheet> {
  final TextEditingController _queryCtrl = TextEditingController();
  Timer? _debounce;
  int _tab = 0; // 0 = From Bookmarks, 1 = Search Catalog
  List<Map<String, dynamic>> _bookmarks = [];
  List<Map<String, dynamic>> _catalog = [];
  late Set<int> _addedIds;
  final Set<int> _busyIds = {};
  bool _loading = true;
  bool _didChange = false;

  @override
  void initState() {
    super.initState();
    _addedIds = Set<int>.from(widget.existingSeriesIds);
    _loadBookmarks();
    _loadCatalog('');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _queryCtrl.dispose();
    super.dispose();
  }

  int? _asInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v?.toString() ?? '');
  }

  Future<void> _loadBookmarks() async {
    try {
      final res = await ApiService.get(ApiEndpoints.bookmarks, forceRefresh: true);
      if (!mounted) return;
      final raw = res.payload is List
          ? res.payload as List
          : (res.payload is Map && res.payload['data'] is List
              ? res.payload['data'] as List
              : const []);
      final normalized = <Map<String, dynamic>>[];
      for (final item in raw) {
        if (item is Map) {
          final inner = item['series'] is Map
              ? Map<String, dynamic>.from(item['series'] as Map)
              : Map<String, dynamic>.from(item);
          if (inner['id'] != null) normalized.add(inner);
        }
      }
      setState(() {
        _bookmarks = normalized;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadCatalog(String query) async {
    try {
      final qs = query.trim().isNotEmpty
          ? '?q=${Uri.encodeComponent(query.trim())}&per_page=20'
          : '?sort=trending&per_page=20';
      final res = await ApiService.get('${ApiEndpoints.search}$qs', forceRefresh: true);
      if (!mounted) return;
      final raw = res.payload is Map && res.payload['data'] is List
          ? res.payload['data'] as List
          : (res.payload is List ? res.payload as List : const []);
      setState(() {
        _catalog = raw
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      });
    } catch (_) {}
  }

  Future<void> _addSeries(int seriesId) async {
    if (_busyIds.contains(seriesId) || _addedIds.contains(seriesId)) return;
    setState(() => _busyIds.add(seriesId));
    try {
      final res = await ApiService.post(
        ApiEndpoints.collectionAddSeries(widget.collectionId),
        body: {'series_id': seriesId},
      );
      if (!mounted) return;
      if (res.success) {
        setState(() {
          _addedIds.add(seriesId);
          _didChange = true;
        });
      }
    } finally {
      if (mounted) setState(() => _busyIds.remove(seriesId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final s = context.strings;
    final q = _queryCtrl.text.trim().toLowerCase();
    final items = _tab == 0
        ? _bookmarks
            .where((b) => q.isEmpty || (b['title']?.toString().toLowerCase().contains(q) ?? false))
            .toList()
        : _catalog;

    return PopScope(
      onPopInvokedWithResult: (_, _) {},
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          14,
          16,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.72,
          child: Column(
            children: [
              Row(
                children: [
                  Icon(Icons.library_add_rounded, color: tokens.accent, size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      s.tr('Add Series to Folder', 'Tambahkan Cerita ke Folder'),
                      style: TextStyle(
                        fontFamily: tokens.displayFamily,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: tokens.textPrimary,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(context, _didChange),
                    child: Text(
                      s.tr('Done', 'Selesai'),
                      style: TextStyle(fontWeight: FontWeight.w800, color: tokens.accent),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // Source Tabs
              Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _tab = 0),
                      child: PopTag(
                        label: s.tr('From Bookmarks', 'Dari Tersimpan'),
                        backgroundColor: _tab == 0 ? tokens.accent : tokens.surfaceAlt,
                        textColor: _tab == 0 ? AppTheme.onColor(tokens.accent) : tokens.textPrimary,
                        borderColor: _tab == 0 ? tokens.accent : tokens.border,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _tab = 1),
                      child: PopTag(
                        label: s.tr('Search Catalog', 'Cari Katalog'),
                        backgroundColor: _tab == 1 ? tokens.accent : tokens.surfaceAlt,
                        textColor: _tab == 1 ? AppTheme.onColor(tokens.accent) : tokens.textPrimary,
                        borderColor: _tab == 1 ? tokens.accent : tokens.border,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _queryCtrl,
                onChanged: (val) {
                  setState(() {});
                  if (_tab == 1) {
                    _debounce?.cancel();
                    _debounce = Timer(
                      const Duration(milliseconds: 350),
                      () => _loadCatalog(val),
                    );
                  }
                },
                style: TextStyle(fontSize: 13.5, color: tokens.textPrimary),
                decoration: InputDecoration(
                  hintText: s.tr('Search story title...', 'Cari judul cerita...'),
                  prefixIcon: Icon(Icons.search_rounded, size: 18, color: tokens.textSecondary),
                  isDense: true,
                  filled: true,
                  fillColor: tokens.surfaceAlt,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(tokens.controlRadius),
                    borderSide: BorderSide(color: tokens.border),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: _loading && items.isEmpty
                    ? Center(child: CircularProgressIndicator(color: tokens.accent))
                    : items.isEmpty
                        ? Center(
                            child: Text(
                              s.tr('No matching stories found.', 'Tidak ada cerita yang cocok.'),
                              style: TextStyle(fontSize: 12.5, color: tokens.textSecondary),
                            ),
                          )
                        : ListView.separated(
                            itemCount: items.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 8),
                            itemBuilder: (_, idx) {
                              final item = items[idx];
                              final sid = _asInt(item['id']) ?? 0;
                              final added = _addedIds.contains(sid);
                              final busy = _busyIds.contains(sid);
                              final cover = item['cover_url'] != null
                                  ? ApiService.getImageUrl(item['cover_url'].toString())
                                  : null;

                              return PopPanel(
                                color: tokens.surfaceAlt,
                                padding: const EdgeInsets.all(8),
                                shadowOffset: const Offset(2, 2),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 42,
                                      height: 56,
                                      decoration: BoxDecoration(
                                        color: tokens.surface,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: tokens.border),
                                      ),
                                      clipBehavior: Clip.antiAlias,
                                      child: cover != null
                                          ? Image.network(
                                              cover,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, _, _) => Icon(
                                                Icons.menu_book_rounded,
                                                size: 18,
                                                color: tokens.textSecondary,
                                              ),
                                            )
                                          : Icon(
                                              Icons.menu_book_rounded,
                                              size: 18,
                                              color: tokens.textSecondary,
                                            ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        item['title']?.toString() ??
                                            s.tr('Untitled', 'Tanpa Judul'),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontFamily: tokens.displayFamily,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                          color: tokens.textPrimary,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    if (added)
                                      PopTag(
                                        label: s.tr('Added', 'Sudah Ada'),
                                        icon: Icons.check_rounded,
                                        backgroundColor: Colors.green.withAlpha(35),
                                        textColor: Colors.green[700],
                                        borderColor: Colors.green,
                                        fontSize: 9.5,
                                      )
                                    else
                                      PopButton(
                                        text: s.tr('Add', 'Tambah'),
                                        height: 32,
                                        fontSize: 11,
                                        isFullWidth: false,
                                        isLoading: busy,
                                        padding: const EdgeInsets.symmetric(horizontal: 12),
                                        onPressed: () => _addSeries(sid),
                                      ),
                                  ],
                                ),
                              );
                            },
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
