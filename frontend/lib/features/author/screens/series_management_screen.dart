import 'package:flutter/material.dart';
import '../widgets/ai_story_partner_sheet.dart';
import '../../../core/services/api_service.dart';
import '../../../core/constants/api_endpoints.dart';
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
  final _searchCtrl = TextEditingController();

  late TabController _tabController;
  final List<String> _tabLabels = ['Draft', 'Published', 'Archived'];
  String _selectedFormat = 'all';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _tabLabels.length, vsync: this);
    final cached = ApiService.getCached(ApiEndpoints.authorSeries);
    if (cached != null && cached.success && cached.payload is List) {
      _allSeries = List<dynamic>.from(cached.payload as List);
      _isLoading = false;
    }
    fetchSeries(silent: _allSeries.isNotEmpty);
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

  Future<void> fetchSeries({bool silent = false}) async {
    if (!silent && _allSeries.isEmpty && mounted) {
      setState(() => _isLoading = true);
    }
    try {
      final response = await ApiService.get(ApiEndpoints.authorSeries);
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
          _loadError = 'Series belum berhasil dimuat. Periksa koneksi dan coba lagi.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _loadError = 'Series belum berhasil dimuat. Periksa koneksi dan coba lagi.';
        });
      }
    }
  }

  Future<void> _fetchSeries() => fetchSeries();

  Future<void> _editSeries(Map<String, dynamic> series) async {
    final updated = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      backgroundColor: AppTheme.tokensOf(context).surface,
      builder: (_) => EditSeriesSheet(series: series),
    );
    if (updated == true && mounted) await fetchSeries(silent: true);
  }

  List<dynamic> _filteredByTab() {
    final tabStatus = _tabLabels[_tabController.index].toLowerCase();
    var list = _allSeries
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
                    : 'Gagal mengubah status series',
              ),
            ),
          );
        }
      }
    } catch (_) {}
  }

  Future<void> _deleteSeries(int id) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Series?'),
        content: const Text(
          'Series dan semua episode di dalamnya akan dihapus.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Hapus'),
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

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);

    return Scaffold(
      backgroundColor: tokens.background,
      body: SafeArea(
        child: Column(
          children: [
            // ─── Header ───
            PopPageHeader(
              title: 'My Series',
              subtitle: 'Kelola seluruh karya cerita AU kamu',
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
                    hintText: 'Cari judul atau genre...',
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
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
            ),

            // ─── Format Filter Pills (Semua / AU Modern / AU Classic) ───
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Wrap(
                runSpacing: 8,
                children: [
                  for (final fmt in const [
                    {
                      'key': 'all',
                      'label': 'Semua',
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
                          backgroundColor: _selectedFormat == fmt['key']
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
                  borderRadius: BorderRadius.circular(tokens.buttonRadius),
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
                  labelPadding: const EdgeInsets.symmetric(horizontal: 4),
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
                  tabs: _tabLabels.map((label) {
                    final count = _allSeries
                        .where(
                          (s) => _matchesStatus(s['status'] as String?, label),
                        )
                        .length;
                    return Tab(child: Text('$label ($count)'));
                  }).toList(),
                ),
              ),
            ),
            const SizedBox(height: 6),

            // ─── Series List ───
            Expanded(
              child: _isLoading
                  ? Center(
                      child: CircularProgressIndicator(color: tokens.accent),
                    )
                  : _loadError != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_loadError!, textAlign: TextAlign.center),
                            TextButton(onPressed: fetchSeries, child: const Text('Coba lagi')),
                          ],
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      color: tokens.accent,
                      onRefresh: fetchSeries,
                      child: _filteredByTab().isEmpty
                          ? LayoutBuilder(
                              builder: (ctx, constraints) =>
                                  SingleChildScrollView(
                                    physics:
                                        const AlwaysScrollableScrollPhysics(),
                                    child: ConstrainedBox(
                                      constraints: BoxConstraints(
                                        minHeight: constraints.maxHeight,
                                      ),
                                      child: _buildEmptyState(tokens),
                                    ),
                                  ),
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 8,
                              ),
                              itemCount: _filteredByTab().length,
                              itemBuilder: (ctx, i) {
                                final series = _filteredByTab()[i];
                                final rawGenres = series['genres'];
                                final genreLabel = rawGenres is List
                                    ? rawGenres
                                          .whereType<Map>()
                                          .map(
                                            (g) => (g['name'] ?? '')
                                                .toString()
                                                .trim(),
                                          )
                                          .where((name) => name.isNotEmpty)
                                          .join(' · ')
                                    : (series['genre'] ?? '').toString();
                                return _SeriesWorkCard(
                                  id: series['id'],
                                  title: series['title'] ?? 'No Title',
                                  coverUrl: series['cover_url'],
                                  genre: genreLabel,
                                  auType: (series['au_type'] ?? 'classic')
                                      .toString(),
                                  episodes: (series['episodes_count'] ?? 0)
                                      .toString(),
                                  views: _formatNumber(
                                    series['total_views'] ?? 0,
                                  ),
                                  status: (series['status'] ?? 'draft')
                                      .toString(),
                                  theme: theme,
                                  tokens: tokens,
                                  onStatusChange: (newStatus) =>
                                      _changeSeriesStatus(
                                        series['id'],
                                        newStatus,
                                      ),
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
                                          seriesTitle:
                                              series['title'] ?? 'Series',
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
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(AppThemeTokens tokens) {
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
                'Belum Ada Series di Tab Ini',
                style: TextStyle(
                  fontFamily: tokens.displayFamily,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: tokens.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Gunakan tombol + untuk membuat series baru kamu!',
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
        ? 'Published'
        : isDraft
        ? 'Draft'
        : isArchived
        ? 'Archived'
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
                            : 'AU KLASIK',
                        icon: auType.toLowerCase() == 'modern'
                            ? Icons.smartphone_rounded
                            : Icons.forum_outlined,
                        isAccent: auType.toLowerCase() == 'modern',
                        fontSize: 9.5,
                      ),
                      if (genre.isNotEmpty)
                        PopTag(label: genre, isAccent: false, fontSize: 10),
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
                        '$views views',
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
                              'Tulis Episode ${(int.tryParse(episodes) ?? 0) + 1}',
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
                const PopupMenuItem(
                  value: 'ai_memory',
                  child: Row(
                    children: [
                      Icon(Icons.psychology_outlined, size: 18),
                      SizedBox(width: 8),
                      Text('Ingatan seri & AI'),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: 'edit',
                  child: Row(
                    children: [
                      Icon(Icons.edit_outlined, size: 18),
                      SizedBox(width: 8),
                      Text('Edit Series'),
                    ],
                  ),
                ),
                const PopupMenuDivider(),
                if (!isPublished)
                  const PopupMenuItem(
                    value: 'published',
                    child: Row(
                      children: [
                        Icon(Icons.publish_outlined, size: 18),
                        SizedBox(width: 8),
                        Text('Publish'),
                      ],
                    ),
                  ),
                if (!isDraft)
                  const PopupMenuItem(
                    value: 'draft',
                    child: Row(
                      children: [
                        Icon(Icons.drafts_outlined, size: 18),
                        SizedBox(width: 8),
                        Text('Move to Draft'),
                      ],
                    ),
                  ),
                if (!isArchived)
                  const PopupMenuItem(
                    value: 'archived',
                    child: Row(
                      children: [
                        Icon(Icons.archive_outlined, size: 18),
                        SizedBox(width: 8),
                        Text('Archive'),
                      ],
                    ),
                  ),
                const PopupMenuDivider(),
                const PopupMenuItem(
                  value: 'delete',
                  child: Row(
                    children: [
                      Icon(Icons.delete_outline, size: 18, color: Colors.red),
                      SizedBox(width: 8),
                      Text('Delete', style: TextStyle(color: Colors.red)),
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
