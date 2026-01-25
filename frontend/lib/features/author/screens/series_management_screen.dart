import 'package:flutter/material.dart';
import '../widgets/ai_story_partner_sheet.dart';
import '../../../core/services/api_service.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/pop_panel.dart';
import '../widgets/edit_series_sheet.dart';
import 'episode_management_screen.dart';

class SeriesManagementScreen extends StatefulWidget {
  const SeriesManagementScreen({super.key});

  @override
  State<SeriesManagementScreen> createState() => SeriesManagementScreenState();
}

class SeriesManagementScreenState extends State<SeriesManagementScreen>
    with
        SingleTickerProviderStateMixin,
        AutomaticKeepAliveClientMixin<SeriesManagementScreen> {
  @override
  bool get wantKeepAlive => true;

  bool _isLoading = true;
  String? _loadError;
  List<dynamic> _allSeries = [];
  List<Map<String, dynamic>> _universes = [];
  bool _universesLoading = true;
  String? _universesError;
  int? _selectedUniverseId;
  final _searchCtrl = TextEditingController();

  late TabController _tabController;
  final List<String> _tabKeys = ['draft', 'published', 'archived'];
  String _selectedFormat = 'all';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabKeys.length, vsync: this);
    final cached = ApiService.getCached(ApiEndpoints.authorSeries);
    if (cached != null && cached.success && cached.payload is List) {
      _allSeries = List<dynamic>.from(cached.payload as List);
      _isLoading = false;
    }
    fetchSeries(silent: _allSeries.isNotEmpty);
    _fetchUniverses();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  bool _matchesStatus(String? seriesStatus, String tabStatus) {
    final s = (seriesStatus ?? '').toLowerCase();
    final tab = tabStatus.toLowerCase();
    if (tab == 'published') {
      return s == 'published' || s == 'ongoing';
    }
    if (tab == 'archived') {
      return s == 'archived' || s == 'completed';
    }
    if (tab == 'draft') {
      return s == 'draft' || s.isEmpty;
    }
    return s == tab;
  }

  Future<void> _fetchUniverses({bool forceRefresh = false}) async {
    if (mounted) {
      setState(() {
        _universesLoading = true;
        _universesError = null;
      });
    }
    try {
      final res = await ApiService.listUniverses(forceRefresh: forceRefresh);
      if (!mounted) return;
      if (res.success && res.payload is Map) {
        final raw = (res.payload as Map)['universes'];
        final list = raw is List
            ? raw
                  .whereType<Map>()
                  .map((e) => Map<String, dynamic>.from(e))
                  .toList()
            : <Map<String, dynamic>>[];
        setState(() {
          _universes = list;
          _universesLoading = false;
          _universesError = null;
          if (_selectedUniverseId != null &&
              !list.any(
                (u) => (u['id'] as num?)?.toInt() == _selectedUniverseId,
              )) {
            _selectedUniverseId = null;
          }
        });
      } else {
        setState(() {
          _universesLoading = false;
          _universesError = AppStrings.current.tr(
            'Unable to load universes right now.',
            'Daftar Universe belum dapat dimuat.',
          );
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _universesLoading = false;
          _universesError = AppStrings.current.tr(
            'Unable to load universes right now.',
            'Daftar Universe belum dapat dimuat.',
          );
        });
      }
    }
  }

  Future<void> _selectUniverse(int? universeId) async {
    if (_selectedUniverseId == universeId) return;
    setState(() => _selectedUniverseId = universeId);
    await fetchSeries(silent: true);
  }

  Future<void> _refreshAll() async {
    await Future.wait([
      fetchSeries(),
      _fetchUniverses(forceRefresh: true),
    ]);
  }

  Future<void> fetchSeries({bool silent = false}) async {
    if (!silent && _allSeries.isEmpty && mounted) {
      setState(() => _isLoading = true);
    }
    try {
      final response = await ApiService.get(
        ApiEndpoints.authorSeries,
        queryParams: _selectedUniverseId != null
            ? {'universe_id': _selectedUniverseId}
            : null,
        forceRefresh: _selectedUniverseId != null,
      );
      if (!mounted) return;
      if (response.success) {
        setState(() {
          _allSeries = response.payload is List
              ? List<dynamic>.from(response.payload as List)
              : [];
          _isLoading = false;
          _loadError = null;
        });
      } else {
        setState(() {
          _isLoading = false;
          _loadError = AppStrings.current.tr(
            'Failed to load series. Check your connection and try again.',
            'Series belum berhasil dimuat. Periksa koneksi dan coba lagi.',
          );
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _loadError = AppStrings.current.tr(
            'Failed to load series. Check your connection and try again.',
            'Series belum berhasil dimuat. Periksa koneksi dan coba lagi.',
          );
        });
      }
    }
  }

  Future<void> _fetchSeries() => fetchSeries();

  Future<void> _openUniverseFormSheet({Map<String, dynamic>? existing}) async {
    final s = context.strings;
    final tokens = AppTheme.tokensOf(context);
    final nameCtrl = TextEditingController(
      text: (existing?['name'] ?? '').toString(),
    );
    final premiseCtrl = TextEditingController(
      text: (existing?['premise'] ?? '').toString(),
    );
    final isEditing = existing != null;
    var saving = false;
    String? formError;

    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: tokens.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            16,
            20,
            MediaQuery.viewInsetsOf(ctx).bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(Icons.public_rounded, color: tokens.accent, size: 22),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        isEditing
                            ? s.tr('Edit Universe', 'Ubah Universe')
                            : s.tr('Create Universe', 'Buat Universe'),
                        style: TextStyle(
                          fontFamily: tokens.displayFamily,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: tokens.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  s.tr(
                    'Group connected stories and reuse characters across series in the same world.',
                    'Satukan beberapa seri dalam satu dunia cerita agar tokoh bisa dipakai lintas seri.',
                  ),
                  style: TextStyle(fontSize: 12.5, color: tokens.textSecondary),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: nameCtrl,
                  maxLength: 160,
                  decoration: InputDecoration(
                    labelText: s.tr('Universe Name', 'Nama Universe'),
                    hintText: s.tr(
                      'e.g. Kota Hujan Saga',
                      'mis. Semesta Kota Hujan',
                    ),
                    border: const OutlineInputBorder(),
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: premiseCtrl,
                  maxLines: 3,
                  maxLength: 1000,
                  decoration: InputDecoration(
                    labelText: s.tr(
                      'World Premise (Optional)',
                      'Premis Dunia (Opsional)',
                    ),
                    hintText: s.tr(
                      'Rules, timeline, or setting shared across this Universe...',
                      'Aturan dunia, latar kota, atau benang merah antar seri...',
                    ),
                    border: const OutlineInputBorder(),
                  ),
                ),
                if (formError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    formError!,
                    style: const TextStyle(color: Colors.red, fontSize: 12),
                  ),
                ],
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.end,
                  children: [
                    if (isEditing)
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.red[700],
                          minimumSize: const Size(48, 48),
                        ),
                        onPressed: saving
                            ? null
                            : () async {
                                final confirm = await showDialog<bool>(
                                  context: ctx,
                                  builder: (dCtx) => AlertDialog(
                                    title: Text(
                                      s.tr('Delete Universe?', 'Hapus Universe?'),
                                    ),
                                    content: Text(
                                      s.tr(
                                        'Your series will stay safe and will simply be detached from this Universe.',
                                        'Seri kamu tetap aman dan hanya dilepas dari Universe ini.',
                                      ),
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(dCtx, false),
                                        child: Text(s.cancel),
                                      ),
                                      TextButton(
                                        style: TextButton.styleFrom(
                                          foregroundColor: Colors.red,
                                        ),
                                        onPressed: () =>
                                            Navigator.pop(dCtx, true),
                                        child: Text(s.delete),
                                      ),
                                    ],
                                  ),
                                );
                                if (confirm != true) return;
                                setModalState(() {
                                  saving = true;
                                  formError = null;
                                });
                                final id = (existing['id'] as num).toInt();
                                final res = await ApiService.deleteUniverse(id);
                                if (!ctx.mounted) return;
                                if (res.success || res.statusCode == 204) {
                                  if (_selectedUniverseId == id) {
                                    _selectedUniverseId = null;
                                  }
                                  Navigator.pop(ctx, true);
                                } else {
                                  setModalState(() {
                                    saving = false;
                                    formError = res.message.isNotEmpty
                                        ? res.message
                                        : s.tr(
                                            'Failed to delete Universe.',
                                            'Gagal menghapus Universe.',
                                          );
                                  });
                                }
                              },
                        icon: const Icon(Icons.delete_outline, size: 18),
                        label: Text(s.delete),
                      ),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: saving ? null : () => Navigator.pop(ctx, false),
                      child: Text(s.cancel),
                    ),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: tokens.accent,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: saving
                          ? null
                          : () async {
                              final name = nameCtrl.text.trim();
                              if (name.isEmpty) {
                                setModalState(
                                  () => formError = s.tr(
                                    'Universe name is required.',
                                    'Nama Universe wajib diisi.',
                                  ),
                                );
                                return;
                              }
                              setModalState(() {
                                saving = true;
                                formError = null;
                              });
                              final res = isEditing
                                  ? await ApiService.updateUniverse(
                                      (existing['id'] as num).toInt(),
                                      name: name,
                                      premise: premiseCtrl.text.trim(),
                                    )
                                  : await ApiService.createUniverse(
                                      name: name,
                                      premise: premiseCtrl.text.trim(),
                                    );
                              if (!ctx.mounted) return;
                              if (res.success) {
                                Navigator.pop(ctx, true);
                              } else {
                                setModalState(() {
                                  saving = false;
                                  formError = res.message.isNotEmpty
                                      ? res.message
                                      : s.tr(
                                          'Unable to save Universe.',
                                          'Universe belum berhasil disimpan.',
                                        );
                                });
                              }
                            },
                      child: Text(
                        saving
                            ? s.saving
                            : isEditing
                            ? s.saveChanges
                            : s.tr('Create Universe', 'Buat Universe'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    nameCtrl.dispose();
    premiseCtrl.dispose();
    if (changed == true && mounted) {
      await _refreshAll();
    }
  }

  Future<void> _editSeries(Map<String, dynamic> series) async {
    final updated = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      backgroundColor: AppTheme.tokensOf(context).surface,
      builder: (_) => EditSeriesSheet(series: series),
    );
    if (updated == true && mounted) await _refreshAll();
  }

  List<dynamic> _seriesInSelectedUniverse() {
    if (_selectedUniverseId == null) return _allSeries;
    return _allSeries
        .where((s) => (s['universe_id'] as num?)?.toInt() == _selectedUniverseId)
        .toList();
  }

  String? _universeNameForId(dynamic rawId) {
    final id = rawId is num ? rawId.toInt() : int.tryParse('$rawId');
    if (id == null) return null;
    for (final u in _universes) {
      if ((u['id'] as num?)?.toInt() == id) {
        final name = (u['name'] ?? '').toString().trim();
        return name.isNotEmpty ? name : null;
      }
    }
    return null;
  }

  List<dynamic> _filteredByTab() {
    final tabStatus = _tabKeys[_tabController.index];
    var list = _seriesInSelectedUniverse()
        .where((s) => _matchesStatus(s['status'] as String?, tabStatus))
        .toList();

    if (_selectedFormat != 'all') {
      list = list
          .where(
            (s) =>
                (s['au_type'] ?? 'classic').toString().toLowerCase() ==
                _selectedFormat,
          )
          .toList();
    }

    // Apply search filter
    final query = _searchCtrl.text.trim().toLowerCase();
    if (query.isNotEmpty) {
      list = list
          .where(
            (s) =>
                (s['title'] ?? '').toString().toLowerCase().contains(query) ||
                (s['genre'] ?? '').toString().toLowerCase().contains(query),
          )
          .toList();
    }

    return list;
  }

  Future<void> _changeSeriesStatus(int id, String newStatus) async {
    try {
      final ApiResponse response;
      if (newStatus == 'published') {
        response = await ApiService.post(ApiEndpoints.authorSeriesPublish(id));
      } else {
        final backendStatus = newStatus == 'archived' ? 'completed' : newStatus;
        response = await ApiService.put(
          '${ApiEndpoints.authorSeries}/$id',
          body: {'status': backendStatus},
        );
      }
      if (response.success) {
        fetchSeries();
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                response.message.isNotEmpty
                    ? response.message
                    : AppStrings.current.tr(
                        'Failed to update series status',
                        'Gagal mengubah status series',
                      ),
              ),
            ),
          );
        }
      }
    } catch (_) {}
  }

  Future<void> _deleteSeries(int id) async {
    final s = context.strings;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.tr('Delete Series?', 'Hapus Series?')),
        content: Text(
          s.tr(
            'This series and all episodes inside it will be deleted.',
            'Series dan semua episode di dalamnya akan dihapus.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: Text(s.delete),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        final response = await ApiService.delete(
          '${ApiEndpoints.authorSeries}/$id',
        );
        if (response.success || response.statusCode == 204) {
          _fetchSeries();
        }
      } catch (_) {}
    }
  }

  String _formatNumber(num number) {
    if (number >= 1000000) return '${(number / 1000000).toStringAsFixed(1)}M';
    if (number >= 1000) return '${(number / 1000).toStringAsFixed(1)}K';
    return number.toInt().toString();
  }

  Map<String, dynamic>? get _selectedUniverse {
    if (_selectedUniverseId == null) return null;
    for (final u in _universes) {
      if ((u['id'] as num?)?.toInt() == _selectedUniverseId) return u;
    }
    return null;
  }

  Widget _buildUniverseSection(AppThemeTokens tokens, AppStrings s) {
    final selected = _selectedUniverse;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: PopPanel(
        padding: const EdgeInsets.all(12),
        borderRadius: tokens.cardRadius,
        shadowOffset: const Offset(2, 2),
        backgroundColor: tokens.surface,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.public_rounded, size: 18, color: tokens.accent),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        s.tr('Story Universes', 'Universe Dunia Cerita'),
                        style: TextStyle(
                          fontFamily: tokens.displayFamily,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: tokens.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                OutlinedButton.icon(
                  key: const Key('create_universe_btn'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: tokens.accent,
                    side: BorderSide(color: tokens.accent, width: 1.4),
                    minimumSize: const Size(48, 48),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                  onPressed: () => _openUniverseFormSheet(),
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: Text(
                    s.tr('New Universe', 'Buat Universe'),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (_universesLoading)
              Row(
                children: [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: tokens.accent,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      s.tr(
                        'Loading story universes...',
                        'Memuat daftar Universe...',
                      ),
                      style: TextStyle(
                        fontSize: 12,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ),
                ],
              )
            else if (_universesError != null)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _universesError!,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.red[700],
                      ),
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: () => _fetchUniverses(forceRefresh: true),
                    child: Text(
                      s.tr('Reload Universes', 'Muat ulang'),
                    ),
                  ),
                ],
              )
            else if (_universes.isEmpty)
              Text(
                s.tr(
                  'No Universe yet. Create one to group connected series and share characters.',
                  'Belum ada Universe. Buat satu untuk menyatukan seri dan tokoh lintas cerita.',
                ),
                style: TextStyle(fontSize: 12, color: tokens.textSecondary),
              )
            else ...[
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(s.tr('All Series', 'Semua Seri')),
                        selected: _selectedUniverseId == null,
                        selectedColor: tokens.accent,
                        labelStyle: TextStyle(
                          color: _selectedUniverseId == null
                              ? Colors.white
                              : tokens.textPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                        materialTapTargetSize: MaterialTapTargetSize.padded,
                        onSelected: (_) => _selectUniverse(null),
                      ),
                    ),
                    for (final u in _universes)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          avatar: Icon(
                            Icons.public_rounded,
                            size: 14,
                            color:
                                _selectedUniverseId ==
                                    (u['id'] as num?)?.toInt()
                                ? Colors.white
                                : tokens.accent,
                          ),
                          label: Text(
                            '${u['name'] ?? 'Universe'} (${(u['series_count'] as num?)?.toInt() ?? 0} · ${(u['character_count'] as num?)?.toInt() ?? 0})',
                          ),
                          selected:
                              _selectedUniverseId == (u['id'] as num?)?.toInt(),
                          selectedColor: tokens.accent,
                          labelStyle: TextStyle(
                            color:
                                _selectedUniverseId ==
                                    (u['id'] as num?)?.toInt()
                                ? Colors.white
                                : tokens.textPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                          materialTapTargetSize: MaterialTapTargetSize.padded,
                          onSelected: (_) =>
                              _selectUniverse((u['id'] as num?)?.toInt()),
                        ),
                      ),
                  ],
                ),
              ),
              if (selected != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: tokens.surfaceSecondary,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: tokens.border.withValues(alpha: 0.6),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              (selected['name'] ?? '').toString(),
                              style: TextStyle(
                                fontFamily: tokens.displayFamily,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: tokens.textPrimary,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: s.tr('Edit Universe', 'Ubah Universe'),
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                            onPressed: () =>
                                _openUniverseFormSheet(existing: selected),
                            icon: Icon(
                              Icons.edit_outlined,
                              size: 18,
                              color: tokens.accent,
                            ),
                          ),
                        ],
                      ),
                      if ((selected['premise'] ?? '')
                          .toString()
                          .trim()
                          .isNotEmpty)
                        Text(
                          (selected['premise'] ?? '').toString().trim(),
                          style: TextStyle(
                            fontSize: 12,
                            color: tokens.textSecondary,
                            height: 1.35,
                          ),
                        )
                      else
                        Text(
                          s.tr(
                            'No world premise added yet.',
                            'Premis dunia belum ditulis.',
                          ),
                          style: TextStyle(
                            fontSize: 11.5,
                            color: tokens.textSecondary,
                          ),
                        ),
                      const SizedBox(height: 4),
                      Text(
                        s.tr(
                          '${(selected['series_count'] as num?)?.toInt() ?? 0} series · ${(selected['character_count'] as num?)?.toInt() ?? 0} shared characters',
                          '${(selected['series_count'] as num?)?.toInt() ?? 0} seri · ${(selected['character_count'] as num?)?.toInt() ?? 0} tokoh bersama',
                        ),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: tokens.accent,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);
    final s = context.strings;

    String tabDisplayLabel(String key) => switch (key) {
      'draft' => s.seriesFilterDraft,
      'published' => s.seriesFilterPublished,
      'archived' => s.tr('Archived', 'Diarsipkan'),
      _ => key,
    };

    final filtered = _filteredByTab();
    final universeSeries = _seriesInSelectedUniverse();

    return Scaffold(
      backgroundColor: tokens.background,
      body: SafeArea(
        child: RefreshIndicator(
          color: tokens.accent,
          onRefresh: _refreshAll,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // ─── Header ───
                    PopPageHeader(
                      title: s.seriesManagementTitle,
                      subtitle: s.tr(
                        'Manage all of your AU stories',
                        'Kelola seluruh karya cerita AU kamu',
                      ),
                    ),

                    // ─── Search Bar ───
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                      child: PopPanel(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 2,
                        ),
                        borderRadius: tokens.inputRadius,
                        shadowOffset: const Offset(2, 2),
                        backgroundColor: tokens.surface,
                        child: TextField(
                          controller: _searchCtrl,
                          onChanged: (_) => setState(() {}),
                          style: TextStyle(
                            fontFamily: tokens.fontFamily,
                            fontSize: 14,
                            color: tokens.textPrimary,
                          ),
                          decoration: InputDecoration(
                            hintText: s.tr(
                              'Search title or genre...',
                              'Cari judul atau genre...',
                            ),
                            hintStyle: TextStyle(
                              fontFamily: tokens.fontFamily,
                              color: tokens.textSecondary,
                              fontSize: 13,
                            ),
                            prefixIcon: Icon(
                              Icons.search,
                              color: tokens.textSecondary,
                              size: 20,
                            ),
                            suffixIcon: _searchCtrl.text.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.clear, size: 18),
                                    onPressed: () {
                                      _searchCtrl.clear();
                                      setState(() {});
                                    },
                                  )
                                : null,
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 12,
                            ),
                          ),
                        ),
                      ),
                    ),

                    // ─── Universe Dunia Cerita ───
                    _buildUniverseSection(tokens, s),

                    // ─── Format Filter Pills (All / AU Modern / AU Classic) ───
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                      child: Wrap(
                        runSpacing: 8,
                        children: [
                          for (final fmt in [
                            {
                              'key': 'all',
                              'label': s.seriesFilterAll,
                              'icon': Icons.apps_rounded,
                            },
                            {
                              'key': 'modern',
                              'label': 'AU Modern',
                              'icon': Icons.smartphone_rounded,
                            },
                            {
                              'key': 'classic',
                              'label': 'AU Classic',
                              'icon': Icons.forum_outlined,
                            },
                          ])
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: GestureDetector(
                                onTap: () => setState(
                                  () => _selectedFormat = fmt['key'] as String,
                                ),
                                child: PopTag(
                                  label: fmt['label'] as String,
                                  icon: fmt['icon'] as IconData,
                                  backgroundColor:
                                      _selectedFormat == fmt['key']
                                      ? tokens.accent
                                      : tokens.surfaceSecondary,
                                  textColor: _selectedFormat == fmt['key']
                                      ? Colors.white
                                      : tokens.textPrimary,
                                  fontSize: 10.5,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),

                    // ─── Comic Pill Tabs ───
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: tokens.surfaceSecondary,
                          borderRadius: BorderRadius.circular(
                            tokens.buttonRadius,
                          ),
                          border: Border.all(
                            color: tokens.border,
                            width: tokens.borderWidth,
                          ),
                        ),
                        child: TabBar(
                          controller: _tabController,
                          onTap: (_) => setState(() {}),
                          indicatorSize: TabBarIndicatorSize.tab,
                          indicator: BoxDecoration(
                            color: tokens.accent,
                            borderRadius: BorderRadius.circular(
                              tokens.buttonRadius - 3,
                            ),
                            border: Border.all(color: tokens.border, width: 1.5),
                          ),
                          labelColor: Colors.white,
                          labelPadding: const EdgeInsets.symmetric(
                            horizontal: 4,
                          ),
                          unselectedLabelColor: tokens.textSecondary,
                          dividerColor: Colors.transparent,
                          labelStyle: TextStyle(
                            fontFamily: tokens.fontFamily,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                          unselectedLabelStyle: TextStyle(
                            fontFamily: tokens.fontFamily,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                          tabs: _tabKeys.map((tabKey) {
                            final count = universeSeries
                                .where(
                                  (item) => _matchesStatus(
                                    item['status'] as String?,
                                    tabKey,
                                  ),
                                )
                                .length;
                            return Tab(
                              child: Text('${tabDisplayLabel(tabKey)} ($count)'),
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                  ],
                ),
              ),
              if (_isLoading)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: CircularProgressIndicator(color: tokens.accent),
                  ),
                )
              else if (_loadError != null)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_loadError!, textAlign: TextAlign.center),
                          TextButton(
                            onPressed: fetchSeries,
                            child: Text(s.retry),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else if (filtered.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _buildEmptyState(tokens, s),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  sliver: SliverList.builder(
                    itemCount: filtered.length,
                    itemBuilder: (ctx, i) {
                      final series = filtered[i];
                      final rawGenres = series['genres'];
                      final genreLabel = rawGenres is List
                          ? rawGenres
                                .whereType<Map>()
                                .map(
                                  (g) => (g['name'] ?? '').toString().trim(),
                                )
                                .where((name) => name.isNotEmpty)
                                .join(' · ')
                          : (series['genre'] ?? '').toString();
                      final universeName =
                          _universeNameForId(series['universe_id']) ??
                          (series['universe_name'] ?? '').toString().trim();
                      final penName =
                          (series['pen_name'] ?? '').toString().trim();
                      return _SeriesWorkCard(
                        id: series['id'],
                        title:
                            series['title'] ?? s.tr('Untitled', 'Tanpa Judul'),
                        coverUrl: series['cover_url'],
                        genre: genreLabel,
                        universeName: universeName.isEmpty
                            ? null
                            : universeName,
                        penName: penName.isEmpty ? null : penName,
                        auType: (series['au_type'] ?? 'classic').toString(),
                        episodes: (series['episodes_count'] ?? 0).toString(),
                        views: _formatNumber(series['total_views'] ?? 0),
                        status: (series['status'] ?? 'draft').toString(),
                        theme: theme,
                        tokens: tokens,
                        onStatusChange: (newStatus) =>
                            _changeSeriesStatus(series['id'], newStatus),
                        onDelete: () => _deleteSeries(series['id']),
                        onEdit: () => _editSeries(
                          Map<String, dynamic>.from(series as Map),
                        ),
                        onQuickWrite: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => EpisodeManagementScreen(
                                seriesId: series['id'],
                                seriesTitle: series['title'] ?? 'Series',
                                autoCreateNextEpisode: true,
                              ),
                            ),
                          );
                          _fetchSeries();
                        },
                        onTap: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => EpisodeManagementScreen(
                                seriesId: series['id'],
                                seriesTitle: series['title'],
                              ),
                            ),
                          );
                          _fetchSeries();
                        },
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

  Widget _buildEmptyState(AppThemeTokens tokens, AppStrings s) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: PopPanel(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          borderRadius: tokens.cardRadius,
          shadowOffset: const Offset(3, 3),
          backgroundColor: tokens.surface,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  color: tokens.surfaceSecondary,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: tokens.border,
                    width: tokens.borderWidth,
                  ),
                ),
                child: Icon(
                  Icons.auto_stories_outlined,
                  size: 34,
                  color: tokens.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                s.tr(
                  'No Series in This Tab Yet',
                  'Belum Ada Series di Tab Ini',
                ),
                style: TextStyle(
                  fontFamily: tokens.displayFamily,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: tokens.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                s.tr(
                  'Use the + button to create your new series!',
                  'Gunakan tombol + untuk membuat series baru kamu!',
                ),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: tokens.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Series Workspace Card (Full CRUD) ───
class _SeriesWorkCard extends StatelessWidget {
  final int id;
  final String title;
  final String? coverUrl;
  final String genre;
  final String? universeName;
  final String? penName;
  final String auType;
  final String episodes;
  final String views;
  final String status;
  final ThemeData theme;
  final AppThemeTokens tokens;
  final Function(String) onStatusChange;
  final VoidCallback onDelete;
  final VoidCallback onQuickWrite;
  final VoidCallback onTap;
  final VoidCallback onEdit;

  const _SeriesWorkCard({
    required this.id,
    required this.title,
    this.coverUrl,
    required this.genre,
    this.universeName,
    this.penName,
    this.auType = 'classic',
    required this.episodes,
    required this.views,
    required this.status,
    required this.theme,
    required this.tokens,
    required this.onStatusChange,
    required this.onDelete,
    required this.onQuickWrite,
    required this.onTap,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final normStatus = status.toLowerCase();
    final isPublished = normStatus == 'published' || normStatus == 'ongoing';
    final isDraft = normStatus == 'draft' || normStatus.isEmpty;
    final isArchived = normStatus == 'archived' || normStatus == 'completed';

    final statusColor = isPublished
        ? Colors.green[700]!
        : isDraft
        ? Colors.orange[800]!
        : isArchived
        ? Colors.red[700]!
        : Colors.blueGrey;

    final displayStatus = isPublished
        ? s.seriesFilterPublished
        : isDraft
        ? s.tr('Draft', 'Draf')
        : isArchived
        ? s.tr('Archived', 'Diarsipkan')
        : '${status[0].toUpperCase()}${status.substring(1)}';

    final resolvedCoverUrl = ApiService.getImageUrl(coverUrl);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: PopPanel(
        onTap: onTap,
        padding: const EdgeInsets.all(10),
        borderRadius: tokens.cardRadius,
        shadowOffset: const Offset(3, 3),
        borderWidth: tokens.borderWidth,
        backgroundColor: tokens.surface,
        child: Row(
          children: [
            // Cover thumbnail with ink border
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(tokens.buttonRadius),
                border: Border.all(
                  color: tokens.border,
                  width: tokens.borderWidth,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(tokens.buttonRadius - 1),
                child: resolvedCoverUrl.isNotEmpty
                    ? Image.network(
                        resolvedCoverUrl,
                        height: 80,
                        width: 58,
                        fit: BoxFit.cover,
                        loadingBuilder: (_, child, progress) {
                          if (progress == null) return child;
                          return Container(
                            width: 58,
                            height: 80,
                            color: tokens.surfaceSecondary,
                            child: Center(
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: tokens.accent,
                              ),
                            ),
                          );
                        },
                        errorBuilder: (_, e, st) => _coverPlaceholder(),
                      )
                    : _coverPlaceholder(),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: tokens.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      PopTag(
                        label: auType.toLowerCase() == 'modern'
                            ? 'AU MODERN'
                            : s.tr('AU CLASSIC', 'AU KLASIK'),
                        icon: auType.toLowerCase() == 'modern'
                            ? Icons.smartphone_rounded
                            : Icons.forum_outlined,
                        isAccent: auType.toLowerCase() == 'modern',
                        fontSize: 9.5,
                      ),
                      if (genre.isNotEmpty)
                        PopTag(label: genre, isAccent: false, fontSize: 10),
                      if (universeName != null && universeName!.isNotEmpty)
                        PopTag(
                          label: universeName!,
                          icon: Icons.public_rounded,
                          isAccent: false,
                          fontSize: 9.5,
                        ),
                      if (penName != null && penName!.isNotEmpty)
                        PopTag(
                          label: penName!,
                          icon: Icons.menu_book_rounded,
                          isAccent: false,
                          fontSize: 9.5,
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 3,
                    runSpacing: 4,
                    children: [
                      Icon(
                        Icons.layers_outlined,
                        size: 13,
                        color: tokens.textSecondary,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        '$episodes ep',
                        style: TextStyle(
                          fontSize: 11,
                          color: tokens.textSecondary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Icon(
                        Icons.visibility_outlined,
                        size: 13,
                        color: tokens.textSecondary,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        s.tr('$views views', '$views tayangan'),
                        style: TextStyle(
                          fontSize: 11,
                          color: tokens.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  GestureDetector(
                    onTap: onQuickWrite,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: tokens.accent, width: 1.3),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.add_circle_outline_rounded,
                            size: 13,
                            color: tokens.accent,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              s.tr(
                                'Write Episode ${(int.tryParse(episodes) ?? 0) + 1}',
                                'Tulis Episode ${(int.tryParse(episodes) ?? 0) + 1}',
                              ),
                              style: TextStyle(
                                fontFamily: tokens.displayFamily,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: tokens.accent,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ─── Tactile 3-dot Menu ───
            PopupMenuButton<String>(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color: tokens.border,
                  width: tokens.borderWidth,
                ),
              ),
              color: tokens.surface,
              onSelected: (action) {
                switch (action) {
                  case 'ai_memory':
                    AiStoryPartnerSheet.show(
                      context,
                      seriesId: id,
                      initialTab: 2,
                    );
                    break;
                  case 'edit':
                    onEdit();
                    break;
                  case 'draft':
                  case 'published':
                  case 'archived':
                    onStatusChange(action);
                    break;
                  case 'delete':
                    onDelete();
                    break;
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'ai_memory',
                  child: Row(
                    children: [
                      const Icon(Icons.psychology_outlined, size: 18),
                      const SizedBox(width: 8),
                      Text(s.tr('Series Memory & AI', 'Ingatan seri & AI')),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'edit',
                  child: Row(
                    children: [
                      const Icon(Icons.edit_outlined, size: 18),
                      const SizedBox(width: 8),
                      Text(s.editSeriesTitle),
                    ],
                  ),
                ),
                const PopupMenuDivider(),
                if (!isPublished)
                  PopupMenuItem(
                    value: 'published',
                    child: Row(
                      children: [
                        const Icon(Icons.publish_outlined, size: 18),
                        const SizedBox(width: 8),
                        Text(s.tr('Publish', 'Terbitkan')),
                      ],
                    ),
                  ),
                if (!isDraft)
                  PopupMenuItem(
                    value: 'draft',
                    child: Row(
                      children: [
                        const Icon(Icons.drafts_outlined, size: 18),
                        const SizedBox(width: 8),
                        Text(s.tr('Move to Draft', 'Pindahkan ke Draf')),
                      ],
                    ),
                  ),
                if (!isArchived)
                  PopupMenuItem(
                    value: 'archived',
                    child: Row(
                      children: [
                        const Icon(Icons.archive_outlined, size: 18),
                        const SizedBox(width: 8),
                        Text(s.tr('Archive', 'Arsipkan')),
                      ],
                    ),
                  ),
                const PopupMenuDivider(),
                PopupMenuItem(
                  value: 'delete',
                  child: Row(
                    children: [
                      const Icon(Icons.delete_outline, size: 18, color: Colors.red),
                      const SizedBox(width: 8),
                      Text(s.delete, style: const TextStyle(color: Colors.red)),
                    ],
                  ),
                ),
              ],
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: tokens.border, width: 1.5),
                ),
                child: Row(
                  children: [
                    Text(
                      displayStatus,
                      style: TextStyle(
                        fontFamily: tokens.fontFamily,
                        fontSize: 11,
                        color: statusColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(Icons.more_vert, size: 14, color: statusColor),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _coverPlaceholder() {
    return Container(
      height: 80,
      width: 58,
      decoration: BoxDecoration(
        color: tokens.surfaceSecondary,
        borderRadius: BorderRadius.circular(tokens.buttonRadius - 1),
      ),
      child: Icon(
        Icons.auto_stories,
        size: 24,
        color: tokens.textSecondary.withValues(alpha: 0.5),
      ),
    );
  }
}
