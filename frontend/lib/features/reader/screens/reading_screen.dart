// reading_screen.dart
import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/auth_provider.dart';
import '../../../core/services/tracking_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/debouncer.dart';
import '../widgets/comment_drawer.dart';
import '../widgets/classic_panel_comments_sheet.dart';
import '../widgets/modern_phone_player.dart';
import '../widgets/music_player_widget.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../author/studio/classic_fase5_reader_logic.dart';
import '../../shared/widgets/report_dialog.dart';
import '../../../core/widgets/loading_screen.dart';
import 'wallet_screen.dart';

class ReadingScreen extends StatefulWidget {
  final int seriesId;
  final int episodeId;
  final String? initialPanelUid;

  const ReadingScreen({
    super.key,
    required this.seriesId,
    required this.episodeId,
    this.initialPanelUid,
  });

  @override
  State<ReadingScreen> createState() => _ReadingScreenState();
}

class _ReadingScreenState extends State<ReadingScreen> {
  final PageController _pageController = PageController();
  final ScrollController _classicScrollController = ScrollController();
  int _currentPage = 0;

  final ValueNotifier<int> _pageIndex = ValueNotifier<int>(0);

  bool _showToolbar = true;
  bool _showMusicPlayer = true;
  Brightness? _readerBrightnessOverride;

  bool _isLoading = true;
  bool _isUnlocking = false;
  bool _isLocked = false;
  bool _isOwnEpisode = false;
  Map<String, dynamic>? _episode;
  String _seriesSlug = '';
  List<dynamic> _pages = [];
  String _auType = 'classic';
  Map<String, dynamic> _phoneConfig = {};
  List<dynamic> _characters = [];
  dynamic _auScript;

  bool _isEpisodeLiked = false;
  int _episodeLikeCount = 0;

  final DateTime _sessionStartedAt = DateTime.now();
  final Set<int> _viewedSlideIndices = <int>{0};
  bool _qualifiedSent = false;
  Timer? _qualifiedDwellTimer;
  final Map<String, bool> _panelBookmarked = <String, bool>{};
  Map<String, dynamic>? _prevEpisode;
  Map<String, dynamic>? _nextEpisode;

  static const int _prefetchAhead = 2;
  static const int _prefetchBehind = 1;
  static const int _prefetchRetention = _prefetchAhead + _prefetchBehind + 2;
  static const double _pageDecodeRatio = 2.0;
  static const int _minPageDecodeWidth = 800;
  static const int _maxPageDecodeWidth = 1600;

  final Set<int> _prefetchedIndices = {};
  int _pageDecodeWidth = _minPageDecodeWidth;
  String _musicUrl = '';

  // Player musik latar dimiliki layar, bukan toolbar. Kalau dimiliki toolbar,
  // menyembunyikan toolbar (mode baca penuh) ikut men-dispose player dan lagu
  // berhenti.
  final BackgroundMusicController _music = BackgroundMusicController();

  final ActionGuard _likeGuard = ActionGuard();
  final ActionGuard _unlockGuard = ActionGuard();

  final Debouncer _progressDebouncer = Debouncer(
    delay: const Duration(milliseconds: 800),
  );
  int? _pendingPageIndex;
  int? _lastSavedPage;

  String get _classicStateKey =>
      'au_classic_state_${widget.seriesId}_${widget.episodeId}';

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _classicScrollController.addListener(_onClassicScroll);
    _fetchEpisodePages();
    _loadEpisodeNeighbours();
    _preloadSeriesPanelBookmarks();
    _qualifiedDwellTimer = Timer(const Duration(milliseconds: 5200), () {
      if (mounted) {
        _checkQualifiedCarouselRead(_currentPage);
      }
    });
  }

  Future<void> _preloadSeriesPanelBookmarks() async {
    if (!_loggedIn) return;
    try {
      final res = await ApiService.get(
        ApiEndpoints.readerBookmarksPanels(
          seriesId: widget.seriesId,
          limit: 50,
        ),
      );
      if (!mounted || !res.success || res.data is! Map) return;
      final list = res.data['bookmarks'];
      if (list is! List) return;
      final next = <String, bool>{};
      for (final item in list) {
        if (item is Map) {
          final uid = (item['panel_uid'] ?? '').toString().trim();
          if (uid.isNotEmpty) {
            next[uid] = true;
          }
        }
      }
      if (next.isEmpty) return;
      setState(() {
        _panelBookmarked.addAll(next);
      });
    } catch (_) {}
  }

  Future<void> _loadEpisodeNeighbours() async {
    try {
      final res = await ApiService.get(
        ApiEndpoints.seriesEpisodes(widget.seriesId),
        queryParams: {'per_page': '100'},
      );
      if (!mounted || !res.success || res.data is! Map) return;
      final list = res.data['data'];
      if (list is! List) return;
      final eps = list
          .whereType<Map>()
          .map((m) => Map<String, dynamic>.from(m))
          .toList();
      final idx = eps.indexWhere((e) => e['id'] == widget.episodeId);
      if (idx < 0 || !mounted) return;
      setState(() {
        _prevEpisode = idx > 0 ? eps[idx - 1] : null;
        _nextEpisode = idx < eps.length - 1 ? eps[idx + 1] : null;
      });
    } catch (_) {}
  }

  String _activePanelUidAt(int index) {
    if (index < 0 || index >= _pages.length) return '';
    final item = _pages[index];
    if (item is Map) {
      return (item['panel_uid'] ?? '').toString().trim();
    }
    return '';
  }

  Future<void> _togglePanelBookmark() async {
    final uid = _activePanelUidAt(_currentPage);
    if (uid.isEmpty || _isLocked) return;
    if (!_loggedIn) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Masuk untuk menyimpan slide ini.')),
      );
      return;
    }
    final prev = _panelBookmarked[uid] ?? false;
    setState(() => _panelBookmarked[uid] = !prev);
    final res = prev
        ? await ApiService.delete(ApiEndpoints.readerPanelBookmark(uid))
        : await ApiService.post(ApiEndpoints.readerPanelBookmark(uid), body: {});
    if (!mounted) return;
    if (!res.success) {
      setState(() => _panelBookmarked[uid] = prev);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res.message.isNotEmpty
                ? res.message
                : 'Gagal memperbarui bookmark slide.',
          ),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(prev ? 'Bookmark slide dihapus.' : 'Slide disimpan!'),
        ),
      );
    }
  }

  void _openPanelComments(AppThemeTokens t) {
    final uid = _activePanelUidAt(_currentPage);
    if (uid.isEmpty || _isLocked) return;
    final userId = context.read<AuthProvider>().user?['id'];
    final currentUserId = userId is int
        ? userId
        : int.tryParse(userId?.toString() ?? '');
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ClassicPanelCommentsSheet(
        panelUid: uid,
        slideNumber: _currentPage + 1,
        currentUserId: currentUserId,
        tokens: t,
      ),
    );
  }

  Future<void> _shareActiveSlide() async {
    final uid = _activePanelUidAt(_currentPage);
    final link = ApiConstants.episodeShareUrl(
      _seriesSlug,
      _episode?['episode_number'],
      fallbackSeriesId: widget.seriesId,
      fallbackEpisodeId: widget.episodeId,
      panelUid: uid,
    );
    await Clipboard.setData(ClipboardData(text: link));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Tautan slide disalin ke clipboard!')),
    );
  }

  void _checkQualifiedCarouselRead(int pageIndex) {
    if (_qualifiedSent || _isLocked || _pages.isEmpty || !_loggedIn) return;
    if (pageIndex < _pages.length) {
      _viewedSlideIndices.add(pageIndex);
    }
    final dwellMs = DateTime.now().difference(_sessionStartedAt).inMilliseconds;
    final reachedEnd = pageIndex >= _pages.length - 1;
    final slidesViewed = _viewedSlideIndices.length;
    if (isQualifiedCarouselRead(
      dwellMs: dwellMs,
      slidesViewed: slidesViewed,
      reachedEnd: reachedEnd,
    )) {
      _qualifiedSent = true;
      unawaited(
        ApiService.post(
          'track/read',
          body: {
            'episode_id': widget.episodeId,
            'last_page': slidesViewed,
            'progress': reachedEnd ? 100.0 : 50.0,
            'dwell_ms': dwellMs,
            'slides_viewed': slidesViewed,
            'qualified': true,
          },
        ).catchError((_) => ApiResponse(success: false, message: '')),
      );
    }
  }

  void _onClassicScroll() {
    if (!_classicScrollController.hasClients) return;
    _progressDebouncer.run(_saveLocalClassicState);
  }

  Future<void> _saveLocalClassicState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final payload = {
        'last_page': _currentPage,
        'scroll_offset': _classicScrollController.hasClients
            ? _classicScrollController.offset
            : 0.0,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      };
      await prefs.setString(_classicStateKey, jsonEncode(payload));
    } catch (_) {}
    _pushClassicStateToServer();
  }

  /// Mengirim posisi baca AU Classic ke server supaya pembaca yang berpindah
  /// perangkat melanjutkan dari titik yang sama.
  ///
  /// Sengaja tidak menunggu hasil dan menelan galat: penyimpanan lokal sudah
  /// dilakukan lebih dulu, jadi jaringan bermasalah tidak boleh mengganggu
  /// pengalaman membaca atau memunculkan pesan galat.
  Future<void> _pushClassicStateToServer() async {
    try {
      if (!_loggedIn) return;
      final offset =
          _classicScrollController.hasClients ? _classicScrollController.offset : 0.0;
      final total = _pages.isEmpty ? 1 : _pages.length;
      await ApiService.put(
        ApiEndpoints.auProgress(widget.seriesId, widget.episodeId),
        body: {
          'mode': 'classic',
          'last_read_block': _currentPage,
          'scroll_offset': offset,
          'progress_percent': ((_currentPage / total) * 100).clamp(0, 100),
        },
      );
    } catch (_) {}
  }

  /// Apakah pembaca sedang masuk. Dibaca dari provider lewat context supaya
  /// bisa dipakai di method yang tidak berada di dalam build().
  bool get _loggedIn => mounted && context.read<AuthProvider>().isLoggedIn;

  /// Mengambil posisi baca tersimpan di server. Bila server belum punya data
  /// untuk episode ini, state lokal yang dipakai, sehingga pembaca lama tidak
  /// kehilangan posisinya.
  Future<Map<String, dynamic>?> _fetchServerAuState() async {
    try {
      if (!_loggedIn) return null;
      final res = await ApiService.get(
        ApiEndpoints.auProgress(widget.seriesId, widget.episodeId),
      );
      if (!res.success) return null;
      final data = res.data;
      if (data is! Map) return null;
      final state = data['au_state'];
      return state is Map ? Map<String, dynamic>.from(state) : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _restoreLocalClassicState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_classicStateKey);
      Map<dynamic, dynamic>? saved;
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) saved = decoded;
      }

      // Bila perangkat ini belum punya state, ambil dari server. Ini yang
      // membuat pembaca bisa mulai di ponsel lalu melanjutkan di web.
      if (saved == null) {
        final remote = await _fetchServerAuState();
        if (remote != null) {
          saved = {
            'last_page': remote['last_read_block'],
            'scroll_offset': remote['scroll_offset'],
          };
        }
      }

      if (saved == null || !mounted) return;
      final savedPage = saved['last_page'];
      final savedOffset = saved['scroll_offset'];
      // Nilai dari JSON bisa berupa int atau num tergantung asalnya (lokal atau
    // server), jadi keduanya diterima.
    final hasPanelTarget = (widget.initialPanelUid ?? '').trim().isNotEmpty;
    if ((hasPanelTarget || savedPage is num) && _pages.isNotEmpty) {
      int? effectiveSaved = savedPage is num ? savedPage.toInt() : null;
      if (!hasPanelTarget &&
          effectiveSaved != null &&
          _pages.length > 1 &&
          effectiveSaved >= _pages.length - 1) {
        effectiveSaved = 0;
      }
      final target = resolveClassicCarouselStartIndex(
        _pages,
        panelUid: widget.initialPanelUid,
        savedPageIndex: effectiveSaved,
      );
      _currentPage = target;
      _pageIndex.value = target;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_pageController.hasClients) {
          _pageController.jumpToPage(target);
        }
      });
    }
      if (savedOffset is num && savedOffset > 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_classicScrollController.hasClients) {
            final maxExt = _classicScrollController.position.maxScrollExtent;
            _classicScrollController.jumpTo(
              savedOffset.toDouble().clamp(0.0, maxExt),
            );
          }
        });
      }
    } catch (_) {}
  }

  Future<void> _promptRestartClassic() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ulangi dari Awal?'),
        content: const Text(
          'Mulai ulang bacaan episode ini dari bagian paling atas / halaman pertama?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Ulangi'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_classicStateKey);
    } catch (_) {}
    setState(() {
      _currentPage = 0;
      _pageIndex.value = 0;
    });
    if (_pageController.hasClients) {
      _pageController.jumpToPage(0);
    }
    if (_classicScrollController.hasClients) {
      _classicScrollController.jumpTo(0);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextWidth = _computePageDecodeWidth();
    if (nextWidth != _pageDecodeWidth) {
      _pageDecodeWidth = nextWidth;
      _prefetchedIndices.clear();
      _prefetchAround(_currentPage);
    }
  }

  int _computePageDecodeWidth() {
    final screenWidth = MediaQuery.sizeOf(context).width;
    return (screenWidth * _pageDecodeRatio).round().clamp(
      _minPageDecodeWidth,
      _maxPageDecodeWidth,
    );
  }

  @override
  void dispose() {
    _qualifiedDwellTimer?.cancel();
    _progressDebouncer.cancel();
    unawaited(_saveLocalClassicState());
    final pending = _pendingPageIndex;
    if (pending != null) {
      unawaited(_saveProgress(pending));
    }
    _classicScrollController.removeListener(_onClassicScroll);
    _classicScrollController.dispose();
    _pageController.dispose();
    _pageIndex.dispose();
    _music.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  Future<void> _fetchEpisodePages() async {
    try {
      final res = await ApiService.get(
        ApiEndpoints.readEpisode(widget.seriesId, widget.episodeId),
      );
      if (res.success) {
        final data = res.payload;
        if (mounted) {
          setState(() {
            _isLocked = data['locked'] ?? false;
            _isOwnEpisode = data['is_own_episode'] ?? false;
            _episode = data['episode'];
            _seriesSlug = (data['series_slug'] ??
                    (_episode?['series'] is Map
                        ? _episode!['series']['slug']
                        : null) ??
                    '')
                .toString()
                .trim();
            _auType = (data['au_type'] ?? 'classic').toString().toLowerCase();
            _phoneConfig = parseJsonMap(data['phone_config']);
            _characters = parseJsonList(data['characters']);
            _auScript = data['au_script'] ?? _episode?['au_script'];
            _isEpisodeLiked = data['is_liked'] ?? false;
            _episodeLikeCount = data['like_count'] ?? 0;
            if (_isLocked) {
              _pages =
                  (data['preview_pages'] as List?) ??
                  (data['pages'] as List?) ??
                  [];
            } else {
              _pages =
                  (data['pages'] as List?) ??
                  (_episode?['pages'] as List?) ??
                  [];
            }
            _isLoading = false;
          });
          final musicPath = _episode?['music_path'];
          _musicUrl = musicPath is String && musicPath.isNotEmpty
              ? ApiService.getImageUrl(musicPath)
              : '';
          // Muat musik di sini (bukan oleh toolbar) supaya pemutaran tidak
          // bergantung pada visibilitas toolbar.
          if (_musicUrl.isNotEmpty) {
            unawaited(_music.load(_musicUrl));
          }
          _pageIndex.value = _currentPage;
          if (_pages.isNotEmpty) {
            _prefetchAround(0);
          }
          await _restoreLocalClassicState();
          if (!_isLocked) {
            TrackingService.trackView(
              seriesId: widget.seriesId,
              episodeId: widget.episodeId,
            );
          }
        }
      } else {
        if (mounted) setState(() => _isLoading = false);
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _saveProgress(int pageIndex) async {
    if (_isLocked || _pages.isEmpty) return;
    final lastPage = pageIndex + 1;
    if (_lastSavedPage == lastPage) return;
    _lastSavedPage = lastPage;
    final progress = (lastPage / _pages.length) * 100;

    try {
      await ApiService.post(
        ApiEndpoints.updateProgress(widget.seriesId, widget.episodeId),
        body: {'last_read_page': lastPage, 'progress_percentage': progress},
      );
    } catch (_) {}
  }

  void _scheduleProgress(int pageIndex) {
    _pendingPageIndex = pageIndex;
    _progressDebouncer.run(() {
      final page = _pendingPageIndex;
      if (page != null) unawaited(_saveProgress(page));
      unawaited(_saveLocalClassicState());
    });
  }

  Future<void> _requestExit() async {
    await _saveLocalClassicState();
    final pending = _pendingPageIndex;
    if (pending != null) {
      unawaited(_saveProgress(pending));
    }
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  String _pageUrlAt(int index) =>
      ApiService.getImageUrl(_pages[index]['image_path']);

  ImageProvider<Object> _pageProvider(String url) =>
      ResizeImage(CachedNetworkImageProvider(url), width: _pageDecodeWidth);

  void _prefetchAround(int index) {
    if (!mounted || _pages.isEmpty) return;

    final start = max(0, index - _prefetchBehind);
    final end = min(_pages.length - 1, index + _prefetchAhead);

    for (int i = start; i <= end; i++) {
      if (_prefetchedIndices.contains(i)) continue;
      final url = _pageUrlAt(i);
      if (url.isEmpty) continue;
      precacheImage(_pageProvider(url), context);
      _prefetchedIndices.add(i);
    }

    _prunePrefetchBookkeeping(index);
  }

  void _prunePrefetchBookkeeping(int index) {
    final keepFrom = index - _prefetchRetention;
    final keepTo = index + _prefetchRetention;
    _prefetchedIndices.removeWhere((i) => i < keepFrom || i > keepTo);
  }

  void _onPageChanged(int index) {
    _currentPage = index;
    _pageIndex.value = index;
    if (index < _pages.length) {
      _prefetchAround(index);
      _scheduleProgress(index);
      _checkQualifiedCarouselRead(index);
    }
  }

  void _toggleReaderBrightness() {
    final current = _readerBrightnessOverride ?? Theme.of(context).brightness;
    setState(() {
      _readerBrightnessOverride = current == Brightness.dark
          ? Brightness.light
          : Brightness.dark;
    });
  }

  Future<void> _showEpisodeMenu(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.flag_rounded),
              title: const Text('Laporkan Episode'),
              onTap: () {
                Navigator.pop(sheetContext);
                ReportDialog.show(
                  context,
                  targetType: 'episode',
                  targetId: widget.episodeId,
                );
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmUnlockEpisode(int coinsRequired) async {
    final userCoins =
        (context.read<AuthProvider>().user?['coins'] as num?)?.toInt() ?? 0;
    final hasEnough = userCoins >= coinsRequired;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(hasEnough ? 'Buka Episode Berbayar?' : 'Saldo Koin Kurang'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Harga episode: $coinsRequired Koin'),
            const SizedBox(height: 4),
            Text('Saldo koinmu: $userCoins Koin'),
            if (!hasEnough) ...[
              const SizedBox(height: 8),
              Text(
                'Kamu masih kurang ${coinsRequired - userCoins} Koin untuk membuka episode ini.',
                style: const TextStyle(color: Colors.red, fontWeight: FontWeight.w600),
              ),
            ] else ...[
              const SizedBox(height: 8),
              Text('Sisa saldo setelah buka: ${userCoins - coinsRequired} Koin'),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          if (!hasEnough)
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx, false);
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const WalletScreen()),
                );
              },
              child: const Text('Top-Up Koin'),
            )
          else
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('Buka ($coinsRequired Koin)'),
            ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await _unlockEpisode();
    }
  }

  Future<void> _unlockEpisode() async {
    if (_isUnlocking) return;
    setState(() => _isUnlocking = true);
    try {
      await _unlockGuard.run(() async {
        try {
          final res = await ApiService.post(
            ApiEndpoints.episodeUnlock(widget.episodeId),
            body: {},
          );
          if (res.success) {
            if (mounted) {
              await context.read<AuthProvider>().refreshProfile();
            }
            if (!mounted) return;
            setState(() {
              _isLoading = true;
              _prefetchedIndices.clear();
            });
            await _fetchEpisodePages();
          } else {
            if (mounted) {
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(SnackBar(content: Text(res.message)));
            }
          }
        } catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Gagal membuka episode. Coba lagi.'),
              ),
            );
          }
        }
      });
    } finally {
      if (mounted) setState(() => _isUnlocking = false);
    }
  }

  Future<void> _toggleEpisodeLike() async {
    _likeGuard.run(() async {
      final wasLiked = _isEpisodeLiked;
      setState(() {
        _isEpisodeLiked = !wasLiked;
        _episodeLikeCount += wasLiked ? -1 : 1;
      });

      try {
        final res = await ApiService.post(
          ApiEndpoints.episodeLikeToggle(widget.seriesId, widget.episodeId),
          body: {},
        );
        if (res.success) {
          final data = res.payload;
          if (mounted) {
            setState(() {
              _isEpisodeLiked = data['liked'] ?? _isEpisodeLiked;
              _episodeLikeCount = data['like_count'] ?? _episodeLikeCount;
            });
          }
        } else {
          if (mounted) {
            setState(() {
              _isEpisodeLiked = wasLiked;
              _episodeLikeCount += wasLiked ? 1 : -1;
            });
          }
        }
      } catch (_) {
        if (mounted) {
          setState(() {
            _isEpisodeLiked = wasLiked;
            _episodeLikeCount += wasLiked ? 1 : -1;
          });
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      final t = AppTheme.tokensOf(context);
      return LoadingScreen(
        color: t.accent,
        backgroundColor: t.readerBackground,
      );
    }

    if (_episode == null) {
      final t = AppTheme.tokensOf(context);
      return Scaffold(
        backgroundColor: t.readerBackground,
        appBar: AppBar(
          title: const Text('Error'),
          backgroundColor: t.readerBackground,
        ),
        body: Center(
          child: Text(
            'Gagal memuat episode',
            style: TextStyle(color: t.textPrimary),
          ),
        ),
      );
    }

    final appTheme = Theme.of(context);
    final auth = context.watch<AuthProvider>();
    final effectiveBrightness =
        _readerBrightnessOverride ?? appTheme.brightness;
    final t = AppTheme.tokensFor(
      preset: auth.designPreset,
      brightness: effectiveBrightness,
      accent: auth.primaryColor,
    );

    final musicPath = _episode!['music_path'];
    final hasMusic = musicPath is String && musicPath.isNotEmpty;
    final total = _pages.length;
    final isDarkReader = effectiveBrightness == Brightness.dark;
    final isModernMode =
        !_isLocked && (_auType == 'modern' || _phoneConfig.isNotEmpty);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        await _requestExit();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: isDarkReader
            ? SystemUiOverlayStyle.light.copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: t.chromeBackground,
                systemNavigationBarIconBrightness: Brightness.light,
              )
            : SystemUiOverlayStyle.dark.copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: t.chromeBackground,
                systemNavigationBarIconBrightness: Brightness.dark,
              ),
        child: Scaffold(
          backgroundColor: isModernMode ? Colors.black : t.readerBackground,
          body: SafeArea(
            child: isModernMode
                ? ModernPhonePlayer(
                    seriesId: widget.seriesId,
                    episodeId: widget.episodeId,
                    phoneConfig: _phoneConfig,
                    auScript: parseJsonMap(_auScript),
                    characters: _characters,
                    fullScreen: true,
                    onBack: _requestExit,
                  )
                : GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _showToolbar = !_showToolbar),
                    child: Stack(
                      children: [
                        if (!_isLocked &&
                            _pages.isEmpty &&
                            _extractClassicBlocks().isNotEmpty)
                          ClassicAuBlockList(
                            controller: _classicScrollController,
                            blocks: _extractClassicBlocks(),
                            characters: _characters,
                            tokens: t,
                            footer: _buildEndPage(t),
                          )
                        else
                          PageView.builder(
                            controller: _pageController,
                            itemCount: _pages.length + 1,
                            onPageChanged: _onPageChanged,
                            itemBuilder: (context, i) {
                              if (i == _pages.length) {
                                if (_isLocked) return _buildPaywallPage(t);
                                return _buildEndPage(t);
                              }
                              return _buildImagePage(i);
                            },
                          ),

                        // ─── Top Chrome ───
                        if (_showToolbar)
                          Positioned(
                            top: 0,
                            left: 0,
                            right: 0,
                            child: ValueListenableBuilder<int>(
                              valueListenable: _pageIndex,
                              builder: (context, page, _) => _TopChrome(
                                tokens: t,
                                title: _episode!['title'] ?? 'Episode',
                                pageLabel: _pageLabel(page, total),
                                locked: _isLocked,
                                hasMusic: hasMusic,
                                showMusic: _showMusicPlayer,
                                musicController: _music,
                                musicTitle:
                                    _episode!['music_title'] ??
                                    'Background Music',
                                onBack: _requestExit,
                                onRestart: _promptRestartClassic,
                                onMore: () => _showEpisodeMenu(context),
                                onCloseMusic: () =>
                                    setState(() => _showMusicPlayer = false),
                              ),
                            ),
                          ),

                        // ─── Bottom Chrome ───
                        if (_showToolbar)
                          Positioned(
                            bottom: 0,
                            left: 0,
                            right: 0,
                            child: ValueListenableBuilder<int>(
                              valueListenable: _pageIndex,
                              builder: (context, page, _) {
                                final metrics = _pageMetrics(page, total);
                                final activeUid = _activePanelUidAt(page);
                                return _BottomChrome(
                                  tokens: t,
                                  pageLabel: metrics.label,
                                  percent: metrics.percent,
                                  progressValue: metrics.progressValue,
                                  liked: _isEpisodeLiked,
                                  likeCount: _episodeLikeCount,
                                  hasMusic: hasMusic,
                                  musicActive: _showMusicPlayer,
                                  isDarkReader: isDarkReader,
                                  hasPanelUid: activeUid.isNotEmpty,
                                  panelBookmarked:
                                      _panelBookmarked[activeUid] ?? false,
                                  onPanelBookmark: _togglePanelBookmark,
                                  onPanelComments: () => _openPanelComments(t),
                                  onPanelShare:
                                      _pages.isNotEmpty ? _shareActiveSlide : null,
                                  onLike: _toggleEpisodeLike,
                                  onComments: () => CommentDrawer.show(
                                    context,
                                    widget.episodeId,
                                  ),
                                  onMusic: () => setState(
                                    () => _showMusicPlayer = !_showMusicPlayer,
                                  ),
                                  onBrightness: _toggleReaderBrightness,
                                );
                              },
                            ),
                          ),

                        if (!_showToolbar)
                          Positioned(
                            top: 8,
                            left: 8,
                            child: SafeArea(
                              child: Material(
                                color: t.chromeBackground.withValues(
                                  alpha: 0.72,
                                ),
                                shape: const CircleBorder(),
                                child: IconButton(
                                  tooltip: 'Kembali',
                                  icon: Icon(
                                    Icons.arrow_back_rounded,
                                    color: t.chromeForeground,
                                  ),
                                  onPressed: _requestExit,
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
    );
  }

  List<dynamic> _extractClassicBlocks() {
    final list = parseJsonList(_auScript);
    if (list.isNotEmpty) return list;
    final map = parseJsonMap(_auScript);
    if (map['blocks'] is List) return map['blocks'] as List;
    return const [];
  }

  String _pageLabel(int page, int total) =>
      total == 0 ? 'AU Classic' : (page >= total ? 'Selesai' : '${page + 1}/$total');

  ({String label, double progressValue, int percent}) _pageMetrics(
    int page,
    int total,
  ) {
    final atEnd = page >= total;
    final progressValue = total == 0 ? 1.0 : (atEnd ? 1.0 : (page + 1) / total);
    return (
      label: total == 0
          ? 'Mode Baca AU Classic'
          : (atEnd
                ? (_isLocked ? 'Pratinjau selesai' : 'Episode selesai')
                : 'Halaman ${page + 1} dari $total'),
      progressValue: progressValue,
      percent: (progressValue * 100).round(),
    );
  }

  Widget _buildImagePage(int index) {
    final url = _pageUrlAt(index);
    final decodeWidth = _pageDecodeWidth;

    return InteractiveViewer(
      minScale: 1.0,
      maxScale: 3.0,
      child: Center(
        child: url.isEmpty
            ? const Icon(Icons.broken_image, size: 64, color: Colors.grey)
            : CachedNetworkImage(
                imageUrl: url,
                memCacheWidth: decodeWidth,
                fit: BoxFit.contain,
                width: double.infinity,
                placeholder: (context, url) => const Center(
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                errorWidget: (context, url, error) => const Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.error, color: Colors.red, size: 48),
                    SizedBox(height: 8),
                    Text(
                      'Gagal memuat halaman',
                      style: TextStyle(color: Colors.grey),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildPaywallPage(AppThemeTokens t) {
    final coinsRequired = _episode!['coin_price'] ?? 0;
    final onAccent = AppTheme.onColor(t.accent);

    final card = Container(
      constraints: const BoxConstraints(maxWidth: 380),
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(t.cardRadius + 4),
        border: Border.all(color: t.border, width: t.borderWidth),
        boxShadow: t.hardShadow
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.3),
                  offset: const Offset(5, 5),
                  blurRadius: 0,
                ),
              ]
            : null,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: t.accent.withValues(alpha: 0.14),
              shape: BoxShape.circle,
              border: Border.all(
                color: t.accent.withValues(alpha: 0.35),
                width: t.borderWidth,
              ),
            ),
            child: Icon(
              _isOwnEpisode ? Icons.visibility_rounded : Icons.lock_rounded,
              size: 28,
              color: t.accent,
            ),
          ),
          const SizedBox(height: 18),
          Text(
            _isOwnEpisode ? 'Episode Premium Kamu' : 'Episode Terkunci',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: t.displayFontFamily,
              fontSize: 22,
              fontWeight: t.displayWeight,
              color: t.textPrimary,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _isOwnEpisode
                ? 'Ini episode premium milikmu (harga $coinsRequired Koin). Kamu tidak bisa membeli episode sendiri : gunakan akun Reader lain untuk mengujinya.'
                : 'Buka episode ini untuk melanjutkan membaca. Kamu akan tetap memilikinya selamanya.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, height: 1.5, color: t.textSecondary),
          ),
          if (!_isOwnEpisode) ...[
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(
                color: t.surfaceAlt,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: t.border.withValues(alpha: 0.7),
                  width: t.borderWidth,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.monetization_on_rounded,
                    size: 18,
                    color: Color(0xFFF59E0B),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '$coinsRequired Koin',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: t.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 22),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _isOwnEpisode ? t.surfaceAlt : t.accent,
                foregroundColor: _isOwnEpisode ? t.textPrimary : onAccent,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(t.controlRadius),
                  side: BorderSide(
                    color: _isOwnEpisode ? t.border : t.accent,
                    width: t.borderWidth,
                  ),
                ),
              ),
              onPressed: _isOwnEpisode
                  ? _requestExit
                  : (_isUnlocking
                      ? null
                      : () => _confirmUnlockEpisode(coinsRequired is int
                          ? coinsRequired
                          : int.tryParse('$coinsRequired') ?? 0)),
              child: _isUnlocking
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: onAccent,
                      ),
                    )
                  : Text(
                      _isOwnEpisode ? 'Kembali' : 'Buka • $coinsRequired Koin',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 80, 24, 120),
        child: card,
      ),
    );
  }

  Widget _buildEndPage(AppThemeTokens t) {
    final onAccent = AppTheme.onColor(t.accent);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 80, 24, 120),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 380),
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
          decoration: BoxDecoration(
            color: t.surface,
            borderRadius: BorderRadius.circular(t.cardRadius + 4),
            border: Border.all(color: t.border, width: t.borderWidth),
            boxShadow: t.hardShadow
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.3),
                      offset: const Offset(5, 5),
                      blurRadius: 0,
                    ),
                  ]
                : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: t.accent.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.check_rounded, size: 30, color: t.accent),
              ),
              const SizedBox(height: 18),
              Text(
                'Episode Selesai',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: t.displayFontFamily,
                  fontSize: 22,
                  fontWeight: t.displayWeight,
                  color: t.textPrimary,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Kamu sudah tamat episode ini. Teruskan ke episode berikutnya atau kembali ke daftar seri.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.5,
                  color: t.textSecondary,
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _toggleEpisodeLike,
                      icon: Icon(
                        _isEpisodeLiked
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        size: 18,
                        color: _isEpisodeLiked ? t.accent : t.textSecondary,
                      ),
                      label: Text('$_episodeLikeCount suka'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: t.textPrimary,
                        side: BorderSide(color: t.border, width: t.borderWidth),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(t.controlRadius),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () =>
                          CommentDrawer.show(context, widget.episodeId),
                      icon: Icon(
                        Icons.mode_comment_outlined,
                        size: 18,
                        color: t.textSecondary,
                      ),
                      label: const Text('Komentar'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: t.textPrimary,
                        side: BorderSide(color: t.border, width: t.borderWidth),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(t.controlRadius),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                ],
              ),
              if (_prevEpisode != null || _nextEpisode != null) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    if (_prevEpisode != null)
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Navigator.pushReplacement(
                              context,
                              MaterialPageRoute(
                                builder: (_) => ReadingScreen(
                                  seriesId: widget.seriesId,
                                  episodeId: _prevEpisode!['id'] as int,
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.chevron_left_rounded, size: 18),
                          label: const Text('Prev Part'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: t.textPrimary,
                            side: BorderSide(color: t.border, width: t.borderWidth),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(t.controlRadius),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                        ),
                      ),
                    if (_prevEpisode != null && _nextEpisode != null)
                      const SizedBox(width: 10),
                    if (_nextEpisode != null &&
                        !(_nextEpisode!['is_premium'] == true &&
                            _nextEpisode!['is_unlocked'] != true &&
                            !_isOwnEpisode))
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () {
                            Navigator.pushReplacement(
                              context,
                              MaterialPageRoute(
                                builder: (_) => ReadingScreen(
                                  seriesId: widget.seriesId,
                                  episodeId: _nextEpisode!['id'] as int,
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.chevron_right_rounded, size: 18),
                          label: const Text('Next Part'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: t.surfaceAlt,
                            foregroundColor: t.textPrimary,
                            elevation: 0,
                            side: BorderSide(color: t.border, width: t.borderWidth),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(t.controlRadius),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _requestExit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: t.accent,
                    foregroundColor: onAccent,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(t.controlRadius),
                    ),
                  ),
                  child: const Text(
                    'Kembali ke Seri',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════
// CHROME WIDGETS

class _TopChrome extends StatelessWidget {
  const _TopChrome({
    required this.tokens,
    required this.title,
    required this.pageLabel,
    required this.locked,
    required this.hasMusic,
    required this.showMusic,
    required this.musicController,
    required this.musicTitle,
    required this.onBack,
    required this.onRestart,
    required this.onMore,
    required this.onCloseMusic,
  });

  final AppThemeTokens tokens;
  final String title;
  final String pageLabel;
  final bool locked;
  final bool hasMusic;
  final bool showMusic;
  final BackgroundMusicController musicController;
  final String musicTitle;
  final VoidCallback onBack;
  final VoidCallback onRestart;
  final VoidCallback onMore;
  final VoidCallback onCloseMusic;

  @override
  Widget build(BuildContext context) {
    final t = tokens;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 26),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            t.chromeBackground.withValues(alpha: 0.98),
            t.chromeBackground.withValues(alpha: 0.82),
            t.chromeBackground.withValues(alpha: 0),
          ],
          stops: const [0, 0.72, 1],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              _ChromeButton(
                tokens: t,
                icon: Icons.arrow_back_rounded,
                onTap: onBack,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Text(
                          locked ? 'PRATINJAU' : 'EPISODE',
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.4,
                            color: t.accent,
                          ),
                        ),
                        if (locked) ...[
                          const SizedBox(width: 6),
                          Icon(Icons.lock_rounded, size: 10, color: t.accent),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: t.displayFontFamily,
                        fontSize: 15,
                        fontWeight: t.displayWeight,
                        color: t.chromeForeground,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: t.surface.withValues(alpha: 0.82),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: t.border.withValues(alpha: 0.9),
                    width: t.borderWidth,
                  ),
                ),
                child: Text(
                  pageLabel,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: t.chromeForeground,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              _ChromeButton(
                tokens: t,
                icon: Icons.restart_alt_rounded,
                onTap: onRestart,
              ),
              const SizedBox(width: 6),
              _ChromeButton(
                tokens: t,
                icon: Icons.more_horiz_rounded,
                onTap: onMore,
              ),
            ],
          ),
          if (hasMusic && showMusic)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: MusicPlayerWidget(
                musicTitle: musicTitle,
                controller: musicController,
                onClose: onCloseMusic,
              ),
            ),
        ],
      ),
    );
  }
}

class _ChromeButton extends StatelessWidget {
  const _ChromeButton({
    required this.tokens,
    required this.icon,
    required this.onTap,
  });

  final AppThemeTokens tokens;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = tokens;
    return Material(
      color: t.hardShadow ? t.surface : t.surface.withValues(alpha: 0.72),
      elevation: t.hardShadow ? 2 : 0,
      shadowColor: Colors.black,
      shape: CircleBorder(
        side: BorderSide(
          color: t.border.withValues(alpha: 0.9),
          width: t.borderWidth,
        ),
      ),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 38,
          height: 38,
          child: Icon(icon, size: 20, color: t.chromeForeground),
        ),
      ),
    );
  }
}

class _BottomChrome extends StatelessWidget {
  const _BottomChrome({
    required this.tokens,
    required this.pageLabel,
    required this.percent,
    required this.progressValue,
    required this.liked,
    required this.likeCount,
    required this.hasMusic,
    required this.musicActive,
    required this.isDarkReader,
    this.hasPanelUid = false,
    this.panelBookmarked = false,
    this.onPanelBookmark,
    this.onPanelComments,
    this.onPanelShare,
    required this.onLike,
    required this.onComments,
    required this.onMusic,
    required this.onBrightness,
  });

  final AppThemeTokens tokens;
  final String pageLabel;
  final int percent;
  final double progressValue;
  final bool liked;
  final int likeCount;
  final bool hasMusic;
  final bool musicActive;
  final bool isDarkReader;
  final bool hasPanelUid;
  final bool panelBookmarked;
  final VoidCallback? onPanelBookmark;
  final VoidCallback? onPanelComments;
  final VoidCallback? onPanelShare;
  final VoidCallback onLike;
  final VoidCallback onComments;
  final VoidCallback onMusic;
  final VoidCallback onBrightness;

  @override
  Widget build(BuildContext context) {
    final t = tokens;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 42, 16, 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [
            t.chromeBackground.withValues(alpha: 0.98),
            t.chromeBackground.withValues(alpha: 0.86),
            t.chromeBackground.withValues(alpha: 0),
          ],
          stops: const [0, 0.62, 1],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  pageLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: t.chromeForeground.withValues(alpha: 0.78),
                  ),
                ),
              ),
              Text(
                '$percent%',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: t.accent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: progressValue,
              minHeight: t.progressThickness,
              backgroundColor: t.chromeForeground.withValues(alpha: 0.14),
              valueColor: AlwaysStoppedAnimation<Color>(t.accent),
            ),
          ),
          const SizedBox(height: 14),
          if (hasPanelUid || onPanelShare != null) ...[
            Row(
              children: [
                if (hasPanelUid && onPanelBookmark != null) ...[
                  Expanded(
                    child: _ReaderAction(
                      tokens: t,
                      icon: panelBookmarked
                          ? Icons.bookmark_rounded
                          : Icons.bookmark_border_rounded,
                      label: panelBookmarked ? 'Tersimpan' : 'Simpan Slide',
                      active: panelBookmarked,
                      onTap: onPanelBookmark!,
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                if (hasPanelUid && onPanelComments != null) ...[
                  Expanded(
                    child: _ReaderAction(
                      tokens: t,
                      icon: Icons.chat_bubble_outline_rounded,
                      label: 'Komentar Slide',
                      onTap: onPanelComments!,
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                if (onPanelShare != null)
                  Expanded(
                    child: _ReaderAction(
                      tokens: t,
                      icon: Icons.ios_share_rounded,
                      label: 'Share Slide',
                      onTap: onPanelShare!,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          Row(
            children: [
              Expanded(
                child: _ReaderAction(
                  tokens: t,
                  icon: liked
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  label: '$likeCount',
                  active: liked,
                  onTap: onLike,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ReaderAction(
                  tokens: t,
                  icon: Icons.mode_comment_outlined,
                  label: 'Komentar',
                  onTap: onComments,
                ),
              ),
              if (hasMusic) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: _ReaderAction(
                    tokens: t,
                    icon: musicActive
                        ? Icons.music_note_rounded
                        : Icons.music_off_rounded,
                    label: 'Musik',
                    active: musicActive,
                    onTap: onMusic,
                  ),
                ),
              ],
              const SizedBox(width: 8),
              Expanded(
                child: _ReaderAction(
                  tokens: t,
                  icon: isDarkReader
                      ? Icons.light_mode_rounded
                      : Icons.dark_mode_rounded,
                  label: isDarkReader ? 'Terang' : 'Gelap',
                  onTap: onBrightness,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ReaderAction extends StatelessWidget {
  const _ReaderAction({
    required this.tokens,
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  final AppThemeTokens tokens;
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final t = tokens;
    final foreground = active ? t.accent : t.chromeForeground;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(t.controlRadius),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          decoration: BoxDecoration(
            color: active
                ? t.accent.withValues(alpha: 0.16)
                : t.surface.withValues(alpha: t.hardShadow ? 1 : 0.7),
            borderRadius: BorderRadius.circular(t.controlRadius),
            border: Border.all(
              color: active ? t.accent : t.border.withValues(alpha: 0.85),
              width: t.borderWidth,
            ),
            boxShadow: t.hardShadow
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.22),
                      offset: const Offset(2, 2),
                      blurRadius: 0,
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: foreground),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: foreground,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
