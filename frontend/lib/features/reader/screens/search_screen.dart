import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/auth_provider.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/theme/badge_visuals.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/pop_panel.dart';
import 'series_detail_screen.dart';
import 'reader_profile_screen.dart';
import 'author_profile_screen.dart';
import '../widgets/reader_load_error.dart';
import '../../shared/widgets/author_tier_badge.dart';

class SearchScreen extends StatefulWidget {
  final String initialSort;

  const SearchScreen({super.key, this.initialSort = 'trending'});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen>
    with AutomaticKeepAliveClientMixin<SearchScreen> {
  @override
  bool get wantKeepAlive => true;

  final _searchCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final _searchFocus = FocusNode();
  String _selectedGenre = 'all';
  String _selectedAuType = 'all';
  String _sortBy = 'trending';
  List<dynamic> _results = [];
  List<dynamic> _userResults = [];
  List<dynamic> _searchHistory = [];
  List<dynamic> _suggestions = [];
  int _totalResults = 0;
  int _currentPage = 1;
  int _lastPage = 1;
  bool _isLoading = false;
  bool _hasError = false;
  bool _isLoadingMore = false;
  bool _showHistory = false;
  Timer? _debounce;

  static const _genres = [
    'All',
    'Romance',
    'Action',
    'Fantasy',
    'Comedy',
    'Horror',
    'Thriller',
    'Sci-Fi',
    'Slice of Life',
    'Drama',
    'Adventure',
    'Mystery',
    'Sports',
  ];

  List<Map<String, dynamic>> _sortOptions(AppStrings s) => [
    {'key': 'trending', 'label': s.tr('Trending', 'Tren'), 'icon': Icons.local_fire_department},
    {'key': 'popular', 'label': s.tr('Most Popular', 'Terpopuler'), 'icon': Icons.emoji_events},
    {'key': 'new', 'label': s.tr('Newest', 'Terbaru'), 'icon': Icons.new_releases},
    {'key': 'liked', 'label': s.tr('Most Liked', 'Paling Disukai'), 'icon': Icons.favorite},
  ];

  @override
  void initState() {
    super.initState();
    _sortBy = widget.initialSort;
    _scrollCtrl.addListener(_onScroll);
    _searchFocus.addListener(() {
      if (_searchFocus.hasFocus && _searchHistory.isEmpty) {
        _loadSearchHistory();
      }
      setState(() => _showHistory = _searchFocus.hasFocus && _searchCtrl.text.isEmpty);
    });
    _seedInitialResults();
    _performSearch();
  }

  String _buildSearchEndpoint(int page) {
    final params = <String, String>{'sort': _sortBy, 'page': page.toString()};
    if (_searchCtrl.text.trim().isNotEmpty) {
      params['q'] = _searchCtrl.text.trim();
    }
    if (_selectedGenre != 'all' && _selectedGenre != 'All') {
      params['genre'] = _selectedGenre;
    }
    if (_selectedAuType != 'all') {
      params['au_type'] = _selectedAuType;
    }
    final qs = params.entries
        .map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
        .join('&');
    return '${ApiEndpoints.search}?$qs';
  }

  void _seedInitialResults() {
    final cached = ApiService.getCached(_buildSearchEndpoint(1));
    if (cached != null && cached.success) {
      final data = cached.payload;
      final meta = (data is Map && data['meta'] is Map) ? (data['meta'] as Map) : const {};
      final rawResults = (data is Map ? data['data'] : null) ?? (data is List ? data : []);
      final rawUsers = (data is Map ? data['users'] : null) ?? [];
      _results = rawResults is List ? List.from(rawResults) : [];
      _userResults = rawUsers is List ? List.from(rawUsers) : [];
      _totalResults = (meta['total'] as num?)?.toInt() ?? _results.length;
      _currentPage = (meta['page'] as num?)?.toInt() ?? 1;
      _lastPage = (meta['last_page'] as num?)?.toInt() ?? 1;
      _isLoading = false;
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _scrollCtrl.dispose();
    _searchFocus.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _loadSearchHistory() async {
    if (!mounted || !context.read<AuthProvider>().isLoggedIn) return;
    try {
      final res = await ApiService.get(ApiEndpoints.searchHistory);
      if (res.success && mounted) {
        final body = res.payload;
        setState(() => _searchHistory = (body is Map ? body['data'] : body) ?? []);
      }
    } catch (_) {}
  }

  Future<void> _clearSearchHistory() async {
    try {
      await ApiService.delete(ApiEndpoints.clearSearchHistory);
      if (mounted) setState(() => _searchHistory = []);
    } catch (_) {}
  }

  Future<void> _fetchSuggestions(String query) async {
    if (query.length < 2) {
      setState(() => _suggestions = []);
      return;
    }
    try {
      final res = await ApiService.get('${ApiEndpoints.searchSuggestions}?q=$query');
      if (res.success && mounted) {
        final body = res.payload;
        setState(() => _suggestions = (body is Map ? body['data'] : body) ?? []);
      }
    } catch (_) {}
  }

  // ─── Infinite scroll ───
  void _onScroll() {
    if (_scrollCtrl.position.pixels >= _scrollCtrl.position.maxScrollExtent - 200 &&
        !_isLoadingMore &&
        _currentPage < _lastPage) {
      _loadMore();
    }
  }

  void _onSearchChanged(String val) {
    setState(() => _showHistory = val.isEmpty && _searchFocus.hasFocus);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      _fetchSuggestions(val);
      _resetAndSearch();
    });
  }

  void _resetAndSearch() {
    _currentPage = 1;
    final cached = ApiService.getCached(_buildSearchEndpoint(1));
    if (cached != null && cached.success) {
      final data = cached.payload;
      final meta = (data is Map && data['meta'] is Map) ? (data['meta'] as Map) : const {};
      final rawResults = (data is Map ? data['data'] : null) ?? (data is List ? data : []);
      final rawUsers = (data is Map ? data['users'] : null) ?? [];
      setState(() {
        _results = rawResults is List ? List.from(rawResults) : [];
        _userResults = rawUsers is List ? List.from(rawUsers) : [];
        _totalResults = (meta['total'] as num?)?.toInt() ?? _results.length;
        _currentPage = (meta['page'] as num?)?.toInt() ?? 1;
        _lastPage = (meta['last_page'] as num?)?.toInt() ?? 1;
        _isLoading = false;
      });
    } else {
      setState(() => _results = []);
    }
    _performSearch();
  }

  Future<void> _performSearch() async {
    if (mounted) setState(() => _hasError = false);
    if (_results.isEmpty && mounted) {
      setState(() => _isLoading = true);
    }

    try {
      final response = await ApiService.get(_buildSearchEndpoint(_currentPage), forceRefresh: true);

      if (response.success && (response.payload is List || response.payload is Map)) {
        if (!mounted) return;
        final data = response.payload;
        final meta = (data is Map && data['meta'] is Map) ? (data['meta'] as Map) : const {};
        final rawResults = (data is Map ? data['data'] : null) ?? (data is List ? data : []);
        final rawUsers = (data is Map ? data['users'] : null) ?? [];
        setState(() {
          _results = rawResults is List ? List.from(rawResults) : [];
          _userResults = rawUsers is List ? List.from(rawUsers) : [];
          _totalResults = (meta['total'] as num?)?.toInt() ?? _results.length;
          _currentPage = (meta['page'] as num?)?.toInt() ?? 1;
          _lastPage = (meta['last_page'] as num?)?.toInt() ?? 1;
        });
      } else if (mounted) {
        setState(() => _hasError = true);
      }
    } catch (e) {
      debugPrint('Discover error: $e');
      if (mounted) setState(() => _hasError = true);
    }

    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _loadMore() async {
    setState(() => _isLoadingMore = true);

    try {
      final params = <String, String>{'sort': _sortBy, 'page': (_currentPage + 1).toString()};
      if (_searchCtrl.text.trim().isNotEmpty) {
        params['q'] = _searchCtrl.text.trim();
      }
      if (_selectedGenre != 'all' && _selectedGenre != 'All') {
        params['genre'] = _selectedGenre;
      }
      if (_selectedAuType != 'all') {
        params['au_type'] = _selectedAuType;
      }

      final qs = params.entries.map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}').join('&');

      final response = await ApiService.get('${ApiEndpoints.search}?$qs');

      if (response.success) {
        if (!mounted) return;
        final data = response.payload;
        final meta = (data is Map && data['meta'] is Map) ? (data['meta'] as Map) : const {};
        final rawResults = (data is Map ? data['data'] : null) ?? (data is List ? data : []);
        setState(() {
          if (rawResults is List) {
            _results.addAll(rawResults);
          }
          _currentPage = (meta['page'] as num?)?.toInt() ?? _currentPage;
          _lastPage = (meta['last_page'] as num?)?.toInt() ?? _lastPage;
        });
      }
    } catch (_) {}

    if (mounted) setState(() => _isLoadingMore = false);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);
    final s = context.strings;
    final sortOptions = _sortOptions(s);

    return Scaffold(
      backgroundColor: tokens.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ─── Header ───
            PopPageHeader(
              title: s.navExplore,
              subtitle: s.tr(
                'Discover AU stories, creators, and your favorite genres',
                'Cari cerita AU, kreator, dan genre favoritmu',
              ),
              leading: Navigator.canPop(context)
                  ? PopPanel(
                      borderRadius: 18,
                      padding: EdgeInsets.zero,
                      shadowOffset: const Offset(2, 2),
                      color: tokens.surface,
                      child: IconButton(
                        onPressed: () => Navigator.maybePop(context),
                        icon: const Icon(Icons.arrow_back_rounded, size: 18),
                        tooltip: s.back,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                        color: tokens.textPrimary,
                      ),
                    )
                  : null,
              trailing: (!_isLoading && _totalResults > 0)
                  ? PopTag(
                      label: '$_totalResults SERIES',
                      backgroundColor: tokens.accentSecondary,
                      textColor: tokens.textPrimary,
                      fontSize: 9.5,
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    )
                  : null,
            ),

            // ─── Search Bar ───
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: PopPanel(
                borderRadius: tokens.controlRadius,
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                shadowOffset: const Offset(3, 3),
                color: tokens.surface,
                child: TextField(
                  controller: _searchCtrl,
                  focusNode: _searchFocus,
                  onChanged: _onSearchChanged,
                  style: TextStyle(
                    fontFamily: AppTheme.bodyFontFamily,
                    fontSize: 14,
                    color: tokens.textPrimary,
                  ),
                  decoration: InputDecoration(
                    hintText: s.searchHint,
                    hintStyle: TextStyle(
                      fontFamily: AppTheme.bodyFontFamily,
                      color: tokens.textSecondary,
                      fontSize: 13.5,
                    ),
                    prefixIcon: Icon(Icons.search_rounded, color: tokens.textSecondary, size: 20),
                    suffixIcon: _searchCtrl.text.isNotEmpty
                        ? IconButton(
                            icon: Icon(Icons.clear_rounded, size: 18, color: tokens.textSecondary),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() {
                                _suggestions = [];
                                _showHistory = _searchFocus.hasFocus;
                              });
                              _resetAndSearch();
                            },
                          )
                        : null,
                    filled: false,
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                  ),
                ),
              ),
            ),

            // ─── Format AU Filter ───
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Wrap(
                runSpacing: 8,
                children: [
                  for (final fmt in [
                    {'key': 'all', 'label': s.allFormats, 'icon': Icons.apps_rounded},
                    {'key': 'modern', 'label': 'AU Modern', 'icon': Icons.smartphone_rounded},
                    {'key': 'classic', 'label': 'AU Classic', 'icon': Icons.forum_outlined},
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: GestureDetector(
                        onTap: () {
                          setState(() => _selectedAuType = fmt['key'] as String);
                          _resetAndSearch();
                        },
                        child: PopTag(
                          label: fmt['label'] as String,
                          icon: fmt['icon'] as IconData,
                          backgroundColor: _selectedAuType == fmt['key']
                              ? tokens.accent
                              : tokens.surfaceAlt,
                          textColor: _selectedAuType == fmt['key']
                              ? AppTheme.onColor(tokens.accent)
                              : tokens.textPrimary,
                          fontSize: 10.5,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        ),
                      ),
                    ),
                ],
              ),
            ),

            // ─── Genre Tabs ───
            SizedBox(
              height: 36,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: _genres.length,
                itemBuilder: (ctx, i) {
                  final genre = _genres[i];
                  final key = genre.toLowerCase();
                  final isSelected = _selectedGenre == key || (i == 0 && _selectedGenre == 'all');
                  final label = i == 0 ? s.seriesFilterAll : genre;
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: GestureDetector(
                      onTap: () {
                        setState(() => _selectedGenre = key);
                        _resetAndSearch();
                      },
                      child: PopTag(
                        label: label,
                        backgroundColor: isSelected ? tokens.accent : tokens.surfaceAlt,
                        textColor: isSelected ? AppTheme.onColor(tokens.accent) : tokens.textPrimary,
                        fontSize: 11,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                      ),
                    ),
                  );
                },
              ),
            ),

            // ─── Sort Tabs ───
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
              child: SizedBox(
                height: 32,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: sortOptions.map<Widget>((opt) {
                    final isActive = _sortBy == opt['key'];
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: GestureDetector(
                        onTap: () {
                          setState(() => _sortBy = opt['key'] as String);
                          _resetAndSearch();
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: isActive ? tokens.accent : tokens.surfaceAlt,
                            borderRadius: BorderRadius.circular(tokens.controlRadius),
                            border: Border.all(
                              color: isActive ? tokens.accent : tokens.border,
                              width: tokens.borderWidth,
                            ),
                            boxShadow: isActive && tokens.hardShadow
                                ? [BoxShadow(color: tokens.border, offset: const Offset(2, 2))]
                                : null,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                opt['icon'] as IconData,
                                size: 14,
                                color: isActive ? AppTheme.onColor(tokens.accent) : tokens.textSecondary,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                opt['label'] as String,
                                style: TextStyle(
                                  fontFamily: tokens.displayFamily,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: isActive ? AppTheme.onColor(tokens.accent) : tokens.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),

            // ─── Suggestions Overlay ───
            if (_suggestions.isNotEmpty && _searchCtrl.text.isNotEmpty)
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 20),
                constraints: const BoxConstraints(maxHeight: 180),
                decoration: BoxDecoration(
                  color: tokens.surface,
                  borderRadius: BorderRadius.circular(tokens.cardRadius),
                  border: Border.all(color: tokens.border, width: tokens.borderWidth),
                  boxShadow: tokens.hardShadow
                      ? [BoxShadow(color: tokens.border, offset: const Offset(3, 3))]
                      : null,
                ),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: _suggestions.length,
                  itemBuilder: (_, i) {
                    final item = _suggestions[i];
                    final label = item is String ? item : (item['title'] ?? item.toString());
                    return ListTile(
                      dense: true,
                      leading: Icon(Icons.search_rounded, size: 16, color: tokens.textSecondary),
                      title: Text(
                        label,
                        style: TextStyle(
                          fontFamily: AppTheme.bodyFontFamily,
                          fontSize: 13,
                          color: tokens.textPrimary,
                        ),
                      ),
                      onTap: () {
                        _searchCtrl.text = label;
                        _searchCtrl.selection = TextSelection.fromPosition(TextPosition(offset: label.length));
                        setState(() => _suggestions = []);
                        _resetAndSearch();
                      },
                    );
                  },
                ),
              ),

            // ─── Search History ───
            if (_showHistory && _searchHistory.isNotEmpty)
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 20),
                constraints: const BoxConstraints(maxHeight: 200),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          s.searchRecentTitle,
                          style: TextStyle(
                            fontFamily: tokens.displayFamily,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: tokens.textSecondary,
                          ),
                        ),
                        TextButton(
                          onPressed: _clearSearchHistory,
                          child: Text(
                            s.searchClearHistory,
                            style: TextStyle(
                              fontFamily: tokens.displayFamily,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: tokens.accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Flexible(
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: _searchHistory.length,
                        itemBuilder: (_, i) {
                          final h = _searchHistory[i];
                          final query = h is String ? h : (h['query'] ?? h.toString());
                          return ListTile(
                            dense: true,
                            leading: Icon(Icons.history_rounded, size: 16, color: tokens.textSecondary),
                            title: Text(
                              query,
                              style: TextStyle(
                                fontFamily: AppTheme.bodyFontFamily,
                                fontSize: 13,
                                color: tokens.textPrimary,
                              ),
                            ),
                            onTap: () {
                              _searchCtrl.text = query;
                              setState(() => _showHistory = false);
                              _resetAndSearch();
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),

            // ─── Results ───
            Expanded(
              child: _isLoading
                  ? _buildSkeleton()
                  : _hasError
                    ? ReaderLoadError(
                        message: s.tr('Search results could not be loaded.', 'Hasil pencarian belum dapat dimuat.'),
                        onRetry: _performSearch,
                      )
                  : (_results.isEmpty && _userResults.isEmpty)
                  ? _buildEmpty()
                  : ListView.builder(
                      controller: _scrollCtrl,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                      itemCount: (_userResults.isNotEmpty ? 1 : 0) + _results.length + (_isLoadingMore ? 1 : 0),
                      itemBuilder: (ctx, i) {
                        // User results section
                        if (_userResults.isNotEmpty && i == 0) {
                          return _buildUserResultsSection(theme);
                        }
                        final seriesIdx = i - (_userResults.isNotEmpty ? 1 : 0);
                        if (seriesIdx >= _results.length) {
                          return const Padding(
                            padding: EdgeInsets.all(16),
                            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                          );
                        }
                        return _RankCard(rank: seriesIdx + 1, series: _results[seriesIdx], theme: theme);
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Skeleton ───
  Widget _buildSkeleton() {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      itemCount: 6,
      itemBuilder: (_, i) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Colors.grey[50], borderRadius: BorderRadius.circular(16)),
        child: Row(
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(color: Colors.grey[200], shape: BoxShape.circle),
            ),
            const SizedBox(width: 10),
            Container(
              width: 72,
              height: 100,
              decoration: BoxDecoration(color: Colors.grey[200], borderRadius: BorderRadius.circular(12)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 130,
                    height: 14,
                    decoration: BoxDecoration(color: Colors.grey[200], borderRadius: BorderRadius.circular(4)),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: 90,
                    height: 10,
                    decoration: BoxDecoration(color: Colors.grey[200], borderRadius: BorderRadius.circular(4)),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: 60,
                    height: 10,
                    decoration: BoxDecoration(color: Colors.grey[200], borderRadius: BorderRadius.circular(4)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmpty() {
    final s = context.strings;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.search_off_rounded, size: 64, color: Colors.grey[300]),
          const SizedBox(height: 16),
          Text(
            s.searchEmptyTitle,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Colors.grey[600]),
          ),
          const SizedBox(height: 8),
          Text(s.searchEmptySubtitle, style: TextStyle(fontSize: 13, color: Colors.grey[400])),
        ],
      ),
    );
  }

  // ─── User Results Section ───
  Widget _buildUserResultsSection(ThemeData theme) {
    final tokens = AppTheme.tokensOf(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const PopSectionTitle(
          title: 'Users',
          icon: Icons.people_rounded,
        ),
        ..._userResults.map((user) {
          final u = user as Map<String, dynamic>;
          final role = u['role'] ?? 'reader';
          final isAuthor = role == 'author' || u['has_author_profile'] == true;
          final username = u['username'] ?? '';
          final displayName = u['name'] ?? 'Unknown';
          final avatarUrl = ApiService.getImageUrl(u['avatar_url']);
          final level = u['level'] ?? 0;
          final followersCount = u['followers_count'] ?? 0;
          final supporter = u['supporter_level'] as Map<String, dynamic>?;
          final supporterVisual = supporter == null
              ? null
              : tierVisual((supporter['name'] ?? supporter['tier'] ?? '').toString());

          return PopPanel(
            margin: const EdgeInsets.only(bottom: 8),
            borderRadius: tokens.cardRadius,
            shadowOffset: const Offset(2, 2),
            onTap: () {
              final uid = u['id'];
              if (uid == null) return;
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      isAuthor ? AuthorProfileScreen(authorId: uid) : ReaderProfileScreen(userId: uid),
                ),
              );
            },
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                // Avatar
                Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: tokens.border, width: tokens.borderWidth),
                  ),
                  child: CircleAvatar(
                    radius: 22,
                    backgroundColor: tokens.surfaceAlt,
                    backgroundImage: avatarUrl.isNotEmpty ? CachedNetworkImageProvider(avatarUrl) : null,
                    child: avatarUrl.isEmpty ? Icon(Icons.person_rounded, size: 22, color: tokens.textSecondary) : null,
                  ),
                ),
                const SizedBox(width: 12),

                // Name + @username + role badge
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              displayName,
                              style: TextStyle(
                                fontFamily: tokens.displayFamily,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: tokens.textPrimary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (role == 'author' && u['author_tier'] != null) ...[
                            const SizedBox(width: 4),
                            AuthorTierBadge(tier: u['author_tier'], size: 16),
                          ] else if (supporterVisual != null) ...[
                            const SizedBox(width: 4),
                            Icon(supporterVisual.icon, size: 14, color: supporterVisual.color),
                          ],
                        ],
                      ),
                      if (username.isNotEmpty) ...[
                        const SizedBox(height: 1),
                        Text(
                          '@$username',
                          style: TextStyle(
                            fontFamily: AppTheme.bodyFontFamily,
                            fontSize: 12,
                            color: tokens.textSecondary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                      const SizedBox(height: 3),
                      PopTag(
                        label: isAuthor ? 'AUTHOR' : 'LV.$level READER',
                        backgroundColor: tokens.accentSecondary,
                        textColor: tokens.textPrimary,
                        fontSize: 8.5,
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      ),
                    ],
                  ),
                ),

                // Followers
                Column(
                  children: [
                    Text(
                      _formatFollowers(followersCount),
                      style: TextStyle(
                        fontFamily: tokens.displayFamily,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: tokens.textPrimary,
                      ),
                    ),
                    Text(
                      'followers',
                      style: TextStyle(
                        fontFamily: AppTheme.bodyFontFamily,
                        fontSize: 10,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        }),
        if (_results.isNotEmpty)
          const PopSectionTitle(
            title: 'Series',
            icon: Icons.auto_stories_rounded,
          ),
      ],
    );
  }

  String _formatFollowers(int n) {
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
    return n.toString();
  }
}

// ═══════════════════════════════════════════════════════
// Rank Card - List item with PopPanel
// ═══════════════════════════════════════════════════════
class _RankCard extends StatelessWidget {
  final int rank;
  final dynamic series;
  final ThemeData theme;

  const _RankCard({required this.rank, required this.series, required this.theme});

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final s = series is Map ? series : const {};
    final title = s['title'] ?? 'No Title';
    final authorData = s['author'] is Map ? s['author'] : null;
    final authorName = authorData != null ? (authorData['pen_name'] ?? authorData['name'] ?? 'Unknown') : 'Unknown';
    final genre = s['genre'] ?? (s['genres'] is List && (s['genres'] as List).isNotEmpty ? s['genres'][0]['name'] : '');
    final episodesCount = s['episodes_count'] ?? 0;
    final totalViews = s['total_views'] ?? 0;
    final totalLikes = s['total_likes'] ?? 0;
    final coverUrl = s['cover_url'];
    final imageUrl = coverUrl != null ? ApiService.getImageUrl(coverUrl) : '';

    return PopPanel(
      margin: const EdgeInsets.only(bottom: 10),
      borderRadius: tokens.cardRadius,
      shadowOffset: const Offset(3, 3),
      onTap: () {
        final rawId = s['id'];
        final seriesId = rawId is int ? rawId : int.tryParse(rawId?.toString() ?? '');
        if (seriesId != null) {
          Navigator.push(context, MaterialPageRoute(builder: (_) => SeriesDetailScreen(seriesId: seriesId)));
        }
      },
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // ─── Rank Badge ───
          _RankBadge(rank: rank),
          const SizedBox(width: 10),

          // ─── Cover ───
          Container(
            width: 72,
            height: 100,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(tokens.controlRadius),
              border: Border.all(color: tokens.border, width: tokens.borderWidth),
              color: tokens.surfaceAlt,
            ),
            clipBehavior: Clip.antiAlias,
            child: imageUrl.isNotEmpty
                ? Image.network(
                    imageUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (c, e, s) => _coverPlaceholder(tokens),
                  )
                : _coverPlaceholder(tokens),
          ),
          const SizedBox(width: 14),

          // ─── Info ───
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontFamily: tokens.displayFamily,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: tokens.textPrimary,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        authorName,
                        style: TextStyle(
                          fontFamily: AppTheme.bodyFontFamily,
                          fontSize: 12,
                          color: tokens.textSecondary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (authorData != null && authorData['author_tier'] != null) ...[
                      const SizedBox(width: 4),
                      AuthorTierBadge(tier: authorData['author_tier'], size: 14),
                    ],
                  ],
                ),
                const SizedBox(height: 6),

                // Format + Genre chips
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    Builder(
                      builder: (_) {
                        final isModern = (s['au_type'] ?? 'classic').toString().toLowerCase() == 'modern';
                        return PopTag(
                          label: isModern ? 'AU MODERN' : 'AU CLASSIC',
                          icon: isModern ? Icons.smartphone_rounded : Icons.forum_outlined,
                          backgroundColor: isModern ? tokens.accent : tokens.surfaceAlt,
                          textColor: isModern ? AppTheme.onColor(tokens.accent) : tokens.textPrimary,
                          fontSize: 8.5,
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        );
                      },
                    ),
                    if (genre.isNotEmpty)
                      ...genre
                          .split(',')
                          .take(2)
                          .map<Widget>(
                            (g) => PopTag(
                              label: g.trim().toUpperCase(),
                              backgroundColor: tokens.surfaceAlt,
                              textColor: tokens.textPrimary,
                              fontSize: 8.5,
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            ),
                          ),
                  ],
                ),
                const SizedBox(height: 8),

                // Stats
                Row(
                  children: [
                    Icon(Icons.visibility_rounded, size: 13, color: tokens.textSecondary),
                    const SizedBox(width: 3),
                    Text(
                      _formatCount(totalViews),
                      style: TextStyle(
                        fontFamily: AppTheme.bodyFontFamily,
                        fontSize: 11,
                        color: tokens.textSecondary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Icon(Icons.favorite_rounded, size: 13, color: tokens.textSecondary),
                    const SizedBox(width: 3),
                    Text(
                      _formatCount(totalLikes),
                      style: TextStyle(
                        fontFamily: AppTheme.bodyFontFamily,
                        fontSize: 11,
                        color: tokens.textSecondary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Icon(Icons.layers_rounded, size: 13, color: tokens.textSecondary),
                    const SizedBox(width: 3),
                    Text(
                      '$episodesCount ep',
                      style: TextStyle(
                        fontFamily: AppTheme.bodyFontFamily,
                        fontSize: 11,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _coverPlaceholder(AppThemeTokens tokens) => Center(
    child: Icon(Icons.auto_stories_rounded, size: 24, color: tokens.textSecondary),
  );

  String _formatCount(dynamic count) {
    final n = count is int ? count : int.tryParse(count.toString()) ?? 0;
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
    return n.toString();
  }
}

// ─── Rank Badge Widget ───
class _RankBadge extends StatelessWidget {
  final int rank;
  const _RankBadge({required this.rank});

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);

    if (rank <= 3) {
      final bg = switch (rank) {
        1 => const Color(0xFFFFD700), // Gold
        2 => const Color(0xFFE2E8F0), // Silver
        3 => const Color(0xFFE2A066), // Bronze
        _ => tokens.surfaceAlt,
      };

      return Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(tokens.controlRadius),
          border: Border.all(color: tokens.border, width: tokens.borderWidth),
          boxShadow: tokens.hardShadow
              ? [BoxShadow(color: tokens.border, offset: const Offset(2, 2))]
              : null,
        ),
        child: Center(
          child: Text(
            '#$rank',
            style: const TextStyle(
              color: Colors.black,
              fontWeight: FontWeight.w800,
              fontSize: 11,
            ),
          ),
        ),
      );
    }

    return SizedBox(
      width: 30,
      child: Center(
        child: Text(
          '#$rank',
          style: TextStyle(
            fontFamily: tokens.displayFamily,
            color: tokens.textSecondary,
            fontWeight: FontWeight.w700,
            fontSize: 12,
          ),
        ),
      ),
    );
  }
}
