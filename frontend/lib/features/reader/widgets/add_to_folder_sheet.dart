import 'package:flutter/material.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/services/api_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/pop_panel.dart';
import '../../shared/widgets/guest_auth_prompt.dart';

/// Reusable bottom sheet to save or remove a series across the reader's custom
/// Library folders, plus create a new folder and save the series in one step.
class AddToFolderSheet extends StatefulWidget {
  final int seriesId;
  final String title;
  final String? coverUrl;

  const AddToFolderSheet({
    super.key,
    required this.seriesId,
    required this.title,
    this.coverUrl,
  });

  static Future<void> show(
    BuildContext context, {
    required int seriesId,
    required String title,
    String? coverUrl,
  }) async {
    if (!requireAuthForAction(
      context,
      actionEn: 'organize stories into folders',
      actionId: 'mengelompokkan cerita ke folder',
    )) {
      return;
    }
    final tokens = AppTheme.tokensOf(context);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: tokens.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => AddToFolderSheet(
        seriesId: seriesId,
        title: title,
        coverUrl: coverUrl,
      ),
    );
  }

  @override
  State<AddToFolderSheet> createState() => _AddToFolderSheetState();
}

class _AddToFolderSheetState extends State<AddToFolderSheet> {
  final TextEditingController _newFolderCtrl = TextEditingController();
  List<Map<String, dynamic>> _folders = [];
  final Set<int> _busyIds = {};
  bool _loading = true;
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    _loadFolders();
  }

  @override
  void dispose() {
    _newFolderCtrl.dispose();
    super.dispose();
  }

  int? _asInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v?.toString() ?? '');
  }

  Future<void> _loadFolders() async {
    if (mounted) setState(() => _loading = true);
    try {
      final res = await ApiService.get(
        '${ApiEndpoints.collections}?series_id=${widget.seriesId}',
        forceRefresh: true,
      );
      if (!mounted) return;
      final raw = res.payload is Map ? res.payload['data'] : res.payload;
      if (res.success && raw is List) {
        setState(() {
          _folders = raw
              .whereType<Map>()
              .map((m) => Map<String, dynamic>.from(m))
              .toList();
          _loading = false;
        });
      } else {
        setState(() => _loading = false);
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggleFolder(Map<String, dynamic> folder) async {
    final folderId = _asInt(folder['id']);
    if (folderId == null || _busyIds.contains(folderId)) return;
    final s = AppStrings.current;
    final alreadyIn = folder['contains_series'] == true;

    setState(() => _busyIds.add(folderId));
    try {
      final res = alreadyIn
          ? await ApiService.delete(
              ApiEndpoints.collectionRemoveSeries(folderId, widget.seriesId),
            )
          : await ApiService.post(
              ApiEndpoints.collectionAddSeries(folderId),
              body: {'series_id': widget.seriesId},
            );
      if (!mounted) return;
      if (res.success) {
        final prevCount = _asInt(folder['series_count']) ?? 0;
        setState(() {
          folder['contains_series'] = !alreadyIn;
          folder['series_count'] = alreadyIn
              ? (prevCount > 0 ? prevCount - 1 : 0)
              : prevCount + 1;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 1),
            content: Text(
              alreadyIn
                  ? s.tr('Removed from folder', 'Dihapus dari folder')
                  : s.tr('Saved to folder', 'Disimpan ke folder'),
            ),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              res.message.isNotEmpty
                  ? res.message
                  : s.tr('Failed to update folder', 'Gagal memperbarui folder'),
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busyIds.remove(folderId));
    }
  }

  Future<void> _createAndAdd() async {
    final name = _newFolderCtrl.text.trim();
    if (name.isEmpty || _creating) return;
    final s = AppStrings.current;
    setState(() => _creating = true);
    try {
      final createRes = await ApiService.post(
        ApiEndpoints.collections,
        body: {'name': name},
      );
      if (!mounted) return;
      if (!createRes.success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              createRes.message.isNotEmpty
                  ? createRes.message
                  : s.tr('Failed to create folder', 'Gagal membuat folder'),
            ),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }
      final payload = createRes.payload;
      final newId = payload is Map ? _asInt(payload['id']) : null;
      if (newId != null) {
        await ApiService.post(
          ApiEndpoints.collectionAddSeries(newId),
          body: {'series_id': widget.seriesId},
        );
      }
      _newFolderCtrl.clear();
      await _loadFolders();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 2),
            content: Text(
              s.tr('Folder created and series saved!', 'Folder dibuat dan cerita disimpan!'),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final s = context.strings;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + bottomInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.78,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: tokens.border.withAlpha(110),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Icon(Icons.create_new_folder_outlined, color: tokens.accent, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.tr('Save to Folder', 'Simpan ke Folder'),
                        style: TextStyle(
                          fontFamily: tokens.displayFamily,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: tokens.textPrimary,
                        ),
                      ),
                      Text(
                        widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: tokens.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: Icon(Icons.close_rounded, color: tokens.textSecondary),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_loading)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 28),
                child: Center(
                  child: CircularProgressIndicator(color: tokens.accent),
                ),
              )
            else if (_folders.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: PopPanel(
                  color: tokens.surfaceAlt,
                  padding: const EdgeInsets.all(14),
                  shadowOffset: const Offset(2, 2),
                  child: Row(
                    children: [
                      Icon(Icons.folder_open_rounded, color: tokens.textSecondary, size: 24),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          s.tr(
                            'You have no folders yet. Create one below to organize your favorite stories!',
                            'Belum ada folder. Buat folder baru di bawah untuk merapikan cerita favoritmu!',
                          ),
                          style: TextStyle(fontSize: 12, color: tokens.textSecondary),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _folders.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, idx) {
                    final folder = _folders[idx];
                    final folderId = _asInt(folder['id']) ?? 0;
                    final contains = folder['contains_series'] == true;
                    final busy = _busyIds.contains(folderId);
                    final count = _asInt(folder['series_count']) ?? 0;
                    final cover = folder['cover_url'] != null &&
                            folder['cover_url'].toString().isNotEmpty
                        ? ApiService.getImageUrl(folder['cover_url'])
                        : null;

                    return PopPanel(
                      onTap: busy ? null : () => _toggleFolder(folder),
                      color: contains ? tokens.accent.withAlpha(24) : tokens.surfaceAlt,
                      borderColor: contains ? tokens.accent : tokens.border,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      shadowOffset: const Offset(2, 2),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: tokens.surface,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: tokens.border, width: 1.2),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: cover != null
                                ? Image.network(
                                    cover,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => Icon(
                                      Icons.folder_rounded,
                                      color: tokens.accent,
                                      size: 20,
                                    ),
                                  )
                                : Icon(
                                    Icons.folder_rounded,
                                    color: tokens.accent,
                                    size: 20,
                                  ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  folder['name']?.toString() ??
                                      s.tr('Untitled Folder', 'Folder Tanpa Nama'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: tokens.displayFamily,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: tokens.textPrimary,
                                  ),
                                ),
                                Text(
                                  s.tr('$count stories', '$count cerita'),
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: tokens.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (busy)
                            SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: tokens.accent,
                              ),
                            )
                          else
                            Icon(
                              contains
                                  ? Icons.check_circle_rounded
                                  : Icons.add_circle_outline_rounded,
                              color: contains ? tokens.accent : tokens.textSecondary,
                              size: 22,
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _newFolderCtrl,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _createAndAdd(),
                    style: TextStyle(fontSize: 13.5, color: tokens.textPrimary),
                    decoration: InputDecoration(
                      hintText: s.tr('New folder name...', 'Nama folder baru...'),
                      hintStyle: TextStyle(fontSize: 13, color: tokens.textSecondary),
                      isDense: true,
                      filled: true,
                      fillColor: tokens.surfaceAlt,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(tokens.controlRadius),
                        borderSide: BorderSide(color: tokens.border, width: tokens.borderWidth),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(tokens.controlRadius),
                        borderSide: BorderSide(color: tokens.accent, width: tokens.borderWidth),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                PopButton(
                  text: s.tr('Create & Add', 'Buat & Simpan'),
                  height: 44,
                  fontSize: 12,
                  isFullWidth: false,
                  isLoading: _creating,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  onPressed: _createAndAdd,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
