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
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/debouncer.dart';
import '../widgets/comment_drawer.dart';
import '../widgets/modern_phone_player.dart';
import '../../author/modern/modern_document.dart' show modernCast;
import '../widgets/modern_reader_mode.dart';
import '../widgets/modern_external_webview.dart';
import '../widgets/music_player_widget.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../author/studio/classic_fase5_reader_logic.dart';
import '../../shared/widgets/guest_auth_prompt.dart';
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

class _ReadingScreenState extends State<ReadingScreen>
    with WidgetsBindingObserver {
  final PageController _pageController = PageController();
  final ScrollController _classicScrollController = ScrollController();
  int _currentPage = 0;

  final ValueNotifier<int> _pageIndex = ValueNotifier<int>(0);

  bool _showToolbar = true;
  bool _showMusicPlayer = true;
  Brightness? _readerBrightnessOverride;

  bool _isLoading = true;
  String _readError = '';
  int _readGeneration = 0;
  String? _readerIdentity;
  bool _isUnlocking = false;
  bool _isLocked = false;
  bool _modernPasscodeRequired = false;
  bool _legacyPasscodeRequired = false;
  bool _ageConfirmed = false;
  String _modernSourceType = 'studio',
      _externalUrl = '',
      _externalReadToken = '';
  bool _externalBookmarked = false;
  final ActionGuard _externalBookmarkGuard = ActionGuard();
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
  int _episodeViewsCount = 0;
  int _episodeCommentsCount = 0;
  bool _isVerticalReadMode = false;

  final DateTime _sessionStartedAt = DateTime.now();
  final Set<int> _viewedSlideIndices = <int>{0};
  bool _qualifiedSent = false;
  Timer? _qualifiedDwellTimer;
  List<Map<String, dynamic>> _allEpisodes = [];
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
    WidgetsBinding.instance.addObserver(this);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _classicScrollController.addListener(_onClassicScroll);
    _fetchEpisodePages();
    _loadEpisodeNeighbours();
    _loadReadModePreference();
    _qualifiedDwellTimer = Timer(const Duration(milliseconds: 5200), () {
      if (mounted) {
        _checkQualifiedCarouselRead(_currentPage);
      }
    });
  }

  Future<void> _loadReadModePreference() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('altverse_classic_read_mode');
      if (mounted && saved == 'vertical') {
        setState(() => _isVerticalReadMode = true);
      }
    } catch (_) {}
  }

  Future<void> _toggleReadMode() async {
    final nextVertical = !_isVerticalReadMode;
    setState(() => _isVerticalReadMode = nextVertical);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'altverse_classic_read_mode',
        nextVertical ? 'vertical' : 'horizontal',
      );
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
      if (!mounted) return;
      setState(() {
        _allEpisodes = eps;
        if (idx >= 0) {
          _prevEpisode = idx > 0 ? eps[idx - 1] : null;
          _nextEpisode = idx < eps.length - 1 ? eps[idx + 1] : null;
        }
      });
    } catch (_) {}
  }

  Future<void> _shareEpisode() async {
    final link = ApiConstants.episodeShareUrl(
      _seriesSlug,
      _episode?['episode_number'],
      fallbackSeriesId: widget.seriesId,
      fallbackEpisodeId: widget.episodeId,
    );
    await Clipboard.setData(ClipboardData(text: link));
    if (!mounted) return;
    final s = AppStrings.current;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          s.tr('Episode link copied!', 'Tautan episode disalin!'),
        ),
      ),
    );
  }

  Future<void> _confirmNextEpisode() async {
    final next = _nextEpisode;
    if (next == null) return;
    final s = AppStrings.current;
    final t = AppTheme.tokensOf(context);
    final epNum = next['episode_number'] ?? next['id'];
    final epTitle = (next['title'] ?? '').toString().trim();
    final coinPrice = (next['coin_price'] as num?)?.toInt() ?? 0;
    final isLockedNext =
        coinPrice > 0 && next['is_unlocked'] != true && !_isOwnEpisode;

    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: t.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(t.cardRadius + 4),
          side: BorderSide(color: t.border, width: t.borderWidth),
        ),
        title: Text(
          s.tr('Jump to the next episode?', 'Lanjut ke episode berikutnya?'),
          style: TextStyle(
            fontFamily: t.displayFontFamily,
            fontSize: 17,
            fontWeight: t.displayWeight,
            color: t.textPrimary,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: t.surfaceAlt,
                borderRadius: BorderRadius.circular(t.controlRadius),
                border: Border.all(color: t.border, width: t.borderWidth),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Episode #$epNum',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: t.textPrimary,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: isLockedNext
                              ? Colors.amber.withValues(alpha: 0.16)
                              : Colors.green.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          isLockedNext
                              ? '$coinPrice ${s.tr('Coins', 'Koin')}'
                              : s.tr('Free', 'Gratis'),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: isLockedNext
                                ? Colors.amber.shade700
                                : Colors.green.shade700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (epTitle.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      epTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: t.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              s.tr(
                'You can jump directly to the next episode without returning to the series page.',
                'Kamu bisa langsung lanjut ke episode berikutnya tanpa perlu kembali ke halaman detail seri.',
              ),
              style: TextStyle(fontSize: 12, color: t.textSecondary),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'list'),
            child: Text(s.tr('Episode List', 'Daftar Episode')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'cancel'),
            child: Text(s.tr('Stay Here', 'Tetap di Sini')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, 'next'),
            style: ElevatedButton.styleFrom(
              backgroundColor: t.accent,
              foregroundColor: AppTheme.onColor(t.accent),
              elevation: 0,
            ),
            child: Text(s.tr('Next Episode', 'Lanjut Episode')),
          ),
        ],
      ),
    );

    if (!mounted) return;
    if (action == 'next') {
      _openNeighbour(next);
    } else if (action == 'list') {
      _showEpisodeSwitcher(context);
    }
  }

  Future<void> _showEpisodeSwitcher(BuildContext context) async {
    if (_allEpisodes.isEmpty) return;
    final s = context.strings;
    final t = AppTheme.tokensOf(context);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: t.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => DraggableScrollableSheet(
        initialChildSize: 0.65,
        minChildSize: 0.4,
        maxChildSize: 0.9,
        expand: false,
        builder: (_, scrollCtrl) => Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: t.border,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 10),
              child: Row(
                children: [
                  Icon(Icons.list_rounded, color: t.accent, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${s.tr('Episodes', 'Daftar Episode')} (${_allEpisodes.length})',
                      style: TextStyle(
                        fontFamily: t.displayFontFamily,
                        fontSize: 16,
                        fontWeight: t.displayWeight,
                        color: t.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close_rounded, color: t.textSecondary),
                    onPressed: () => Navigator.pop(sheetCtx),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: t.border),
            Expanded(
              child: ListView.separated(
                controller: scrollCtrl,
                padding: const EdgeInsets.all(12),
                itemCount: _allEpisodes.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (_, idx) {
                  final ep = _allEpisodes[idx];
                  final epId = ep['id'] as int?;
                  final isCurrent = epId == widget.episodeId;
                  final epNum = ep['episode_number'] ?? idx + 1;
                  final title = (ep['title'] ?? '').toString().trim();
                  final coinPrice = (ep['coin_price'] as num?)?.toInt() ?? 0;
                  final isLockedItem =
                      coinPrice > 0 && ep['is_unlocked'] != true && !_isOwnEpisode;
                  return Material(
                    color: isCurrent ? t.accent : t.surfaceAlt,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        Navigator.pop(sheetCtx);
                        if (!isCurrent) {
                          _openNeighbour(ep);
                        }
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Ep. $epNum${title.isNotEmpty ? ' · $title' : ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      color: isCurrent
                                          ? AppTheme.onColor(t.accent)
                                          : t.textPrimary,
                                    ),
                                  ),
                                  if (isCurrent)
                                    Text(
                                      s.tr('Currently reading', 'Sedang dibaca'),
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: AppTheme.onColor(t.accent)
                                            .withValues(alpha: 0.85),
                                      ),
                                    )
                                  else if (ep['is_last_read'] == true)
                                    Text(
                                      s.tr('Last read', 'Terakhir dibaca'),
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: t.accent,
                                      ),
                                    )
                                  else if (ep['is_read'] == true)
                                    Text(
                                      s.tr('Read', 'Sudah dibaca'),
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.green.shade700,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            if (isLockedItem) ...[
                              const SizedBox(width: 8),
                              Icon(
                                Icons.lock_rounded,
                                size: 15,
                                color: isCurrent
                                    ? AppTheme.onColor(t.accent)
                                    : Colors.amber.shade700,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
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
      final offset = _classicScrollController.hasClients
          ? _classicScrollController.offset
          : 0.0;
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

      final hasPanelTarget = (widget.initialPanelUid ?? '').trim().isNotEmpty;

      // Bila perangkat ini belum punya state, ambil dari server. Ini yang
      // membuat pembaca bisa mulai di ponsel lalu melanjutkan di web.
      // A panel deep link is already an explicit reading position, so a new
      // device must be able to honor it even when neither local nor server
      // progress exists.
      if (saved == null && !hasPanelTarget) {
        final remote = await _fetchServerAuState();
        if (remote != null) {
          saved = {
            'last_page': remote['last_read_block'],
            'scroll_offset': remote['scroll_offset'],
          };
        }
      }

      if (!mounted ||
          !shouldRestoreClassicPosition(
            hasSavedState: saved != null,
            hasPanelTarget: hasPanelTarget,
          )) {
        return;
      }
      final savedPage = saved?['last_page'];
      final savedOffset = saved?['scroll_offset'];
      // Nilai dari JSON bisa berupa int atau num tergantung asalnya (lokal atau
      // server), jadi keduanya diterima.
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
    final s = context.strings;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.tr('Restart from Beginning?', 'Ulangi dari Awal?')),
        content: Text(
          s.tr(
            'Restart reading this episode from the very top / first page?',
            'Mulai ulang bacaan episode ini dari bagian paling atas / halaman pertama?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(s.tr('Restart', 'Ulangi')),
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
    final auth = context.watch<AuthProvider>();
    final identity = '${auth.isLoggedIn}:${auth.user?['id'] ?? 'guest'}';
    final previousIdentity = _readerIdentity;
    _readerIdentity = identity;
    if (previousIdentity != null && previousIdentity != identity) {
      _ageConfirmed = false;
      unawaited(_fetchEpisodePages());
    }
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
    WidgetsBinding.instance.removeObserver(this);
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
    final generation = ++_readGeneration;
    setState(() {
      _isLoading = true;
      _readError = '';
      _externalUrl = _externalReadToken = _musicUrl = '';
      _episode = null;
      _pages = [];
      _phoneConfig = {};
      _characters = [];
      _auScript = null;
    });
    await _music.clear();
    if (!mounted || generation != _readGeneration) return;
    try {
      final res = await ApiService.get(
        ApiEndpoints.readEpisode(widget.seriesId, widget.episodeId),
        forceRefresh: true,
      );
      if (!mounted || generation != _readGeneration) return;
      if (res.success && res.payload is Map) {
        final data = res.payload;
        final rating = data['age_rating']?.toString();
        if (!_ageConfirmed && (rating == '17+' || rating == '18+')) {
          final s = AppStrings.current;
          final accepted = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text(s.tr('Age-restricted ($rating)', 'Bacaan usia $rating')),
              content: Text(
                s.tr(
                  'Continue only if you meet the age requirement for this story.',
                  'Lanjutkan hanya jika usiamu memenuhi batas usia cerita ini.',
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text(s.back),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text(s.tr('I am $rating', 'Saya berusia $rating')),
                ),
              ],
            ),
          );
          if (!mounted || generation != _readGeneration) return;
          if (accepted != true) {
            setState(() {
              _isLoading = false;
              _readError = s.tr(
                'Age confirmation is required to read this episode.',
                'Konfirmasi usia diperlukan untuk membaca episode ini.',
              );
            });
            return;
          }
          _ageConfirmed = true;
        }
        if (mounted) {
          setState(() {
            _isLocked = data['locked'] ?? false;
            _modernPasscodeRequired = data['modern_passcode_required'] == true;
            _legacyPasscodeRequired = data['legacy_passcode_required'] == true;
            _isOwnEpisode = data['is_own_episode'] ?? false;
            _episode = data['episode'];
            _modernSourceType =
                '${data['modern_source_type'] ?? _episode?['modern_source_type'] ?? 'studio'}';
            _externalUrl = !_isLocked ? '${data['external_url'] ?? ''}' : '';
            _externalReadToken = !_isLocked
                ? '${data['external_read_token'] ?? ''}'
                : '';
            if (_episode != null) {
              _episode = {
                ..._episode!,
                if (!_isLocked && data.containsKey('music_path'))
                  'music_path': data['music_path'],
                if (!_isLocked && data.containsKey('music_title'))
                  'music_title': data['music_title'],
              };
            }
            _seriesSlug =
                (data['series_slug'] ??
                        (_episode?['series'] is Map
                            ? _episode!['series']['slug']
                            : null) ??
                        '')
                    .toString()
                    .trim();
            _auType = (data['au_type'] ?? 'classic').toString().toLowerCase();
            final modernDocument = parseJsonMap(data['modern_document']);
            _phoneConfig = parseJsonMap(
              modernDocument['phone'] ?? data['phone_config'],
            );
            _characters = parseJsonList(data['characters']);
            _auScript = _modernPasscodeRequired
                ? <String, dynamic>{}
                : modernDocument['script'] ??
                      data['au_script'] ??
                      _episode?['au_script'];
            _isEpisodeLiked = data['is_liked'] ?? false;
            _episodeLikeCount = (data['like_count'] as num?)?.toInt() ?? 0;
            _episodeViewsCount =
                (data['views_count'] as num?)?.toInt() ??
                (data['total_views'] as num?)?.toInt() ??
                (_episode?['total_views'] as num?)?.toInt() ??
                0;
            _episodeCommentsCount =
                (data['comments_count'] as num?)?.toInt() ??
                (_episode?['comments_count'] as num?)?.toInt() ??
                0;
            if (_modernPasscodeRequired) {
              _pages = [];
            } else if (_isLocked) {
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
          _musicUrl = !_isLocked && musicPath is String && musicPath.isNotEmpty
              ? ApiService.getImageUrl(musicPath)
              : '';
          // Muat musik di sini (bukan oleh toolbar) supaya pemutaran tidak
          // bergantung pada visibilitas toolbar.
          if (_musicUrl.isNotEmpty) {
            unawaited(
              _music.load(
                _musicUrl,
                autoplay: _modernSourceType != 'external_link',
              ),
            );
          }
          _pageIndex.value = _currentPage;
          if (_pages.isNotEmpty) {
            _prefetchAround(0);
          }
          if (_modernSourceType != 'external_link') {
            await _restoreLocalClassicState();
          }
          if (!_isLocked && _loggedIn) {
            unawaited(_loadExternalBookmark());
          }
          if (!_isLocked &&
              !_modernPasscodeRequired &&
              _modernSourceType != 'external_link') {
            TrackingService.trackView(
              seriesId: widget.seriesId,
              episodeId: widget.episodeId,
            );
          }
        }
      } else {
        setState(() {
          _isLoading = false;
          _readError = res.message.isEmpty
              ? AppStrings.current.tr(
                  'Unable to load episode. Please try again.',
                  'Episode belum dapat dimuat. Coba lagi.',
                )
              : res.message;
        });
      }
    } catch (_) {
      if (mounted && generation == _readGeneration) {
        setState(() {
          _isLoading = false;
          _readError = AppStrings.current.tr(
            'Unable to load episode. Check your connection and try again.',
            'Episode belum dapat dimuat. Periksa koneksi dan coba lagi.',
          );
        });
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_music.resume());
    } else {
      unawaited(_music.suspend());
    }
  }

  Future<void> _loadExternalBookmark() async {
    final response = await ApiService.get(
      ApiEndpoints.bookmarkCheck(widget.seriesId),
    );
    if (mounted && response.success && response.payload is Map) {
      setState(
        () => _externalBookmarked =
            response.payload['bookmarked'] == true ||
            response.payload['is_bookmarked'] == true,
      );
    }
  }

  Future<void> _toggleExternalBookmark() async {
    if (!requireAuthForAction(
      context,
      actionEn: 'save this series',
      actionId: 'menyimpan seri ini',
    )) {
      return;
    }
    await _externalBookmarkGuard.run(() async {
      final response = await ApiService.post(
        ApiEndpoints.bookmarkToggle(widget.seriesId),
      );
      if (!mounted) return;
      if (response.success) {
        setState(
          () => _externalBookmarked = response.payload is Map
              ? response.payload['bookmarked'] == true ||
                    response.payload['is_bookmarked'] == true
              : !_externalBookmarked,
        );
      } else {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(response.message)));
      }
    });
  }

  Future<bool> _qualifyExternalRead() async {
    if (_isLocked || _externalReadToken.isEmpty) return false;
    final response = await ApiService.post(
      'reader/series/${widget.seriesId}/episodes/${widget.episodeId}/external-read',
      body: {'token': _externalReadToken},
    );
    if (!mounted) return false;
    if (response.success && response.payload is Map) {
      return response.payload['qualified'] == true;
    }
    if ([401, 403, 404, 409, 410].contains(response.statusCode)) {
      await _fetchEpisodePages();
    }
    return false;
  }

  void _openNeighbour(Map<String, dynamic> episode) {
    final id = (episode['id'] as num?)?.toInt();
    if (id == null) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => ReadingScreen(seriesId: widget.seriesId, episodeId: id),
      ),
    );
  }

  Widget _episodeMusicControl() {
    final s = context.strings;
    return _showMusicPlayer
        ? Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: MusicPlayerWidget(
              musicTitle:
                  '${_episode?['music_title'] ?? s.tr('Background music', 'Musik latar')}',
              controller: _music,
              onClose: () {
                _music.pause();
                setState(() => _showMusicPlayer = false);
              },
            ),
          )
        : Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () {
                setState(() => _showMusicPlayer = true);
              },
              icon: const Icon(Icons.music_note_outlined),
              label: Text(s.tr('Music controls', 'Kontrol musik')),
            ),
          );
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
    final s = context.strings;
    await showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_allEpisodes.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.list_rounded),
                title: Text(s.tr('Episode List', 'Daftar Episode')),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _showEpisodeSwitcher(context);
                },
              ),
            ListTile(
              leading: Icon(
                _isVerticalReadMode
                    ? Icons.view_carousel_rounded
                    : Icons.view_day_rounded,
              ),
              title: Text(
                _isVerticalReadMode
                    ? s.tr('Switch to Swipe Mode', 'Ubah ke Mode Geser')
                    : s.tr('Switch to Vertical Scroll', 'Ubah ke Gulir Vertikal'),
              ),
              onTap: () {
                Navigator.pop(sheetContext);
                _toggleReadMode();
              },
            ),
            ListTile(
              leading: const Icon(Icons.flag_rounded),
              title: Text(s.tr('Report Episode', 'Laporkan Episode')),
              onTap: () {
                Navigator.pop(sheetContext);
                if (!requireAuthForAction(
                  context,
                  actionEn: 'report content',
                  actionId: 'melaporkan konten',
                )) {
                  return;
                }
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
    final s = context.strings;
    final userCoins =
        (context.read<AuthProvider>().user?['coins'] as num?)?.toInt() ?? 0;
    final hasEnough = userCoins >= coinsRequired;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          hasEnough
              ? s.tr('Unlock Paid Episode?', 'Buka Episode Berbayar?')
              : s.tr('Insufficient Coins', 'Saldo Koin Kurang'),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.tr('Episode price: $coinsRequired Coins', 'Harga episode: $coinsRequired Koin')),
            const SizedBox(height: 4),
            Text(s.tr('Your coin balance: $userCoins Coins', 'Saldo koinmu: $userCoins Koin')),
            if (!hasEnough) ...[
              const SizedBox(height: 8),
              Text(
                s.tr(
                  'You still need ${coinsRequired - userCoins} more Coins to unlock this episode.',
                  'Kamu masih kurang ${coinsRequired - userCoins} Koin untuk membuka episode ini.',
                ),
                style: const TextStyle(
                  color: Colors.red,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ] else ...[
              const SizedBox(height: 8),
              Text(
                s.tr(
                  'Remaining balance after unlock: ${userCoins - coinsRequired} Coins',
                  'Sisa saldo setelah buka: ${userCoins - coinsRequired} Koin',
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.cancel),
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
              child: Text(s.tr('Top Up Coins', 'Top-Up Koin')),
            )
          else
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(
                s.tr('Unlock ($coinsRequired Coins)', 'Buka ($coinsRequired Koin)'),
              ),
            ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await _unlockEpisode();
    }
  }

  Future<void> _unlockEpisode() async {
    if (!requireAuthForAction(
      context,
      actionEn: 'unlock this episode',
      actionId: 'membuka episode ini',
    )) {
      return;
    }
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
              SnackBar(
                content: Text(
                  AppStrings.current.tr(
                    'Failed to unlock episode. Please try again.',
                    'Gagal membuka episode. Coba lagi.',
                  ),
                ),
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
    if (!requireAuthForAction(
      context,
      actionEn: 'like this episode',
      actionId: 'menyukai episode ini',
    )) {
      return;
    }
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

  Widget _modernPlayer(AuthProvider auth) {
    final s = context.strings;
    final t = AppTheme.tokensOf(context);
    return Column(
      children: [
        if (_musicUrl.isNotEmpty) _episodeMusicControl(),
        Expanded(
          child: ModernPhonePlayer(
            key: ValueKey(
              '${auth.user?['id'] ?? 'guest'}:${widget.seriesId}:${widget.episodeId}',
            ),
            seriesId: widget.seriesId,
            episodeId: widget.episodeId,
            episodeTitle: _episode?['title']?.toString(),
            phoneConfig: _phoneConfig,
            auScript: parseJsonMap(_auScript),
            characters: _characters,
            fullScreen: true,
            modernPasscodeRequired:
                _modernPasscodeRequired && !_legacyPasscodeRequired,
            legacyPasscodeRequired: _legacyPasscodeRequired,
            onReaderDocumentLoaded: (document) {
              setState(() {
                _phoneConfig = parseJsonMap(document['phone']);
                _auScript = parseJsonMap(document['script']);
                _characters = _legacyPasscodeRequired
                    ? parseJsonList(document['characters'])
                    : modernCast(_phoneConfig['characters']);
              });
              TrackingService.trackView(
                seriesId: widget.seriesId,
                episodeId: widget.episodeId,
              );
            },
            onBack: _requestExit,
            onReport: auth.isLoggedIn && !_isOwnEpisode
                ? () => ReportDialog.show(
                    context,
                    targetType: 'episode',
                    targetId: widget.episodeId,
                  )
                : null,
          ),
        ),
        // Non-overlapping Compact Episode Engagement & Navigation Bar for AU Modern
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: const Color(0xFF141316),
            border: Border(
              top: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
            ),
          ),
          child: Row(
            children: [
              Icon(
                Icons.visibility_outlined,
                size: 14,
                color: Colors.white.withValues(alpha: 0.65),
              ),
              const SizedBox(width: 4),
              Text(
                '$_episodeViewsCount',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Colors.white.withValues(alpha: 0.78),
                ),
              ),
              const SizedBox(width: 8),
              _ModernDockChip(
                icon: _isEpisodeLiked
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                label: '$_episodeLikeCount',
                active: _isEpisodeLiked,
                activeColor: Colors.pinkAccent,
                onTap: _toggleEpisodeLike,
              ),
              const SizedBox(width: 6),
              _ModernDockChip(
                icon: Icons.mode_comment_outlined,
                label: '$_episodeCommentsCount',
                onTap: () => CommentDrawer.show(context, widget.episodeId),
              ),
              const Spacer(),
              _ModernDockIconButton(
                icon: _externalBookmarked
                    ? Icons.bookmark_rounded
                    : Icons.bookmark_border_rounded,
                active: _externalBookmarked,
                activeColor: Colors.amberAccent,
                tooltip: s.tr('Save story', 'Simpan cerita'),
                onTap: _toggleExternalBookmark,
              ),
              const SizedBox(width: 4),
              _ModernDockIconButton(
                icon: Icons.ios_share_rounded,
                tooltip: s.tr('Share episode', 'Bagikan episode'),
                onTap: _shareEpisode,
              ),
              if (_allEpisodes.isNotEmpty) ...[
                const SizedBox(width: 4),
                _ModernDockIconButton(
                  icon: Icons.list_rounded,
                  tooltip: s.tr('Episode list', 'Daftar episode'),
                  onTap: () => _showEpisodeSwitcher(context),
                ),
              ],
              if (_nextEpisode != null) ...[
                const SizedBox(width: 6),
                Material(
                  color: t.accent,
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: _confirmNextEpisode,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            s.tr('Next', 'Lanjut'),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.onColor(t.accent),
                            ),
                          ),
                          const SizedBox(width: 2),
                          Icon(
                            Icons.arrow_forward_rounded,
                            size: 14,
                            color: AppTheme.onColor(t.accent),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _externalPlayer() => ModernExternalWebView(
    key: ValueKey('external:${widget.seriesId}:${widget.episodeId}'),
    url: _externalUrl,
    title: '${_episode?['title'] ?? 'AU Modern'}',
    onBack: _requestExit,
    onReport: () {
      if (!requireAuthForAction(
        context,
        actionEn: 'report content',
        actionId: 'melaporkan konten',
      )) {
        return;
      }
      ReportDialog.show(
        context,
        targetType: 'episode',
        targetId: widget.episodeId,
      );
    },
    onLike: _toggleEpisodeLike,
    liked: _isEpisodeLiked,
    likeCount: _episodeLikeCount,
    onComments: () => CommentDrawer.show(context, widget.episodeId),
    onBookmark: _toggleExternalBookmark,
    bookmarked: _externalBookmarked,
    onShare: _shareEpisode,
    onPrevious: _prevEpisode == null
        ? null
        : () => _openNeighbour(_prevEpisode!),
    onNext: _nextEpisode == null ? null : _confirmNextEpisode,
    onQualifiedRead: _qualifyExternalRead,
    musicControl: _musicUrl.isEmpty ? null : _episodeMusicControl(),
  );

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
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
          title: Text(s.tr('Episode unavailable', 'Episode belum tersedia')),
          backgroundColor: t.readerBackground,
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _readError.isEmpty
                      ? s.tr('Failed to load episode', 'Gagal memuat episode')
                      : _readError,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: t.textPrimary),
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: _fetchEpisodePages,
                  icon: const Icon(Icons.refresh),
                  label: Text(s.retry),
                ),
              ],
            ),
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
        !_isLocked &&
        (_modernPasscodeRequired ||
            shouldOpenModernReader(
              auType: _auType,
              phoneConfig: _phoneConfig,
              auScript: _auScript,
              pageCount: _pages.length,
            ));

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
            child: !_isLocked && _modernSourceType == 'external_link'
                ? _externalPlayer()
                : isModernMode
                ? _modernPlayer(auth)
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
                        else if (_isVerticalReadMode)
                          NotificationListener<ScrollNotification>(
                            onNotification: (notification) {
                              if (notification is ScrollUpdateNotification &&
                                  _pages.isNotEmpty &&
                                  notification.metrics.maxScrollExtent > 0) {
                                final ratio =
                                    (notification.metrics.pixels /
                                            notification.metrics.maxScrollExtent)
                                        .clamp(0.0, 1.0);
                                final estimatedIdx = (ratio * _pages.length)
                                    .floor()
                                    .clamp(0, _pages.length);
                                if (estimatedIdx != _currentPage) {
                                  _onPageChanged(estimatedIdx);
                                }
                              }
                              return false;
                            },
                            child: ListView.builder(
                              padding: const EdgeInsets.only(top: 64, bottom: 130),
                              itemCount: _pages.length + 1,
                              itemBuilder: (context, i) {
                                if (i == _pages.length) {
                                  if (_isLocked) return _buildPaywallPage(t);
                                  return _buildEndPage(t);
                                }
                                final url = _pageUrlAt(i);
                                return Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(12),
                                    child: url.isEmpty
                                        ? const SizedBox(
                                            height: 220,
                                            child: Center(
                                              child: Icon(
                                                Icons.broken_image,
                                                size: 48,
                                                color: Colors.grey,
                                              ),
                                            ),
                                          )
                                        : CachedNetworkImage(
                                            imageUrl: url,
                                            memCacheWidth: _pageDecodeWidth,
                                            fit: BoxFit.fitWidth,
                                            width: double.infinity,
                                            placeholder: (context, url) =>
                                                const SizedBox(
                                                  height: 280,
                                                  child: Center(
                                                    child:
                                                        CircularProgressIndicator(
                                                          strokeWidth: 2,
                                                        ),
                                                  ),
                                                ),
                                          ),
                                  ),
                                );
                              },
                            ),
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
                                    s.tr('Background Music', 'Musik Latar'),
                                isVerticalMode: _isVerticalReadMode,
                                onToggleReadMode: _toggleReadMode,
                                onEpisodes: _allEpisodes.isNotEmpty
                                    ? () => _showEpisodeSwitcher(context)
                                    : null,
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
                                return _BottomChrome(
                                  tokens: t,
                                  pageLabel: metrics.label,
                                  percent: metrics.percent,
                                  progressValue: metrics.progressValue,
                                  viewsCount: _episodeViewsCount,
                                  liked: _isEpisodeLiked,
                                  likeCount: _episodeLikeCount,
                                  commentsCount: _episodeCommentsCount,
                                  bookmarked: _externalBookmarked,
                                  hasMusic: hasMusic,
                                  musicActive: _showMusicPlayer,
                                  isDarkReader: isDarkReader,
                                  onLike: _toggleEpisodeLike,
                                  onComments: () => CommentDrawer.show(
                                    context,
                                    widget.episodeId,
                                  ),
                                  onBookmark: _toggleExternalBookmark,
                                  onShare: _shareEpisode,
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
                                  tooltip: s.back,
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

  String _pageLabel(int page, int total) {
    final s = AppStrings.current;
    return total == 0
        ? 'AU Classic'
        : (page >= total ? s.tr('Finished', 'Selesai') : '${page + 1}/$total');
  }

  ({String label, double progressValue, int percent}) _pageMetrics(
    int page,
    int total,
  ) {
    final s = AppStrings.current;
    final atEnd = page >= total;
    final progressValue = total == 0 ? 1.0 : (atEnd ? 1.0 : (page + 1) / total);
    return (
      label: total == 0
          ? s.tr('AU Classic Reading Mode', 'Mode Baca AU Classic')
          : (atEnd
                ? (_isLocked
                      ? s.tr('Preview finished', 'Pratinjau selesai')
                      : s.tr('Episode finished', 'Episode selesai'))
                : s.tr('Page ${page + 1} of $total', 'Halaman ${page + 1} dari $total')),
      progressValue: progressValue,
      percent: (progressValue * 100).round(),
    );
  }

  Widget _buildImagePage(int index) {
    final url = _pageUrlAt(index);
    final decodeWidth = _pageDecodeWidth;
    final s = context.strings;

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
                errorWidget: (context, url, error) => Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.error, color: Colors.red, size: 48),
                    const SizedBox(height: 8),
                    Text(
                      s.tr('Failed to load page', 'Gagal memuat halaman'),
                      style: const TextStyle(color: Colors.grey),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildPaywallPage(AppThemeTokens t) {
    final s = context.strings;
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
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: t.surfaceAlt,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: t.border, width: t.borderWidth),
            ),
            child: Text(
              _auType == 'modern'
                  ? s.tr('AU Modern | Phone Sim', 'AU Modern | Simulasi HP')
                  : s.tr('AU Classic | Visual Story', 'AU Classic | Cerita visual'),
              style: TextStyle(
                color: t.textSecondary,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            _isOwnEpisode
                ? s.tr('Your Premium Episode', 'Episode Premium Kamu')
                : s.tr('Locked Episode', 'Episode Terkunci'),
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
                ? s.tr(
                    'This is your own premium episode ($coinsRequired Coins). You cannot purchase your own episode: use another Reader account to test it.',
                    'Ini episode premium milikmu (harga $coinsRequired Koin). Kamu tidak bisa membeli episode sendiri : gunakan akun Reader lain untuk mengujinya.',
                  )
                : s.tr(
                    'Unlock this episode to continue reading. You will keep access to it forever.',
                    'Buka episode ini untuk melanjutkan membaca. Kamu akan tetap memilikinya selamanya.',
                  ),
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
                    s.tr('$coinsRequired Coins', '$coinsRequired Koin'),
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
                        : () => _confirmUnlockEpisode(
                            coinsRequired is int
                                ? coinsRequired
                                : int.tryParse('$coinsRequired') ?? 0,
                          )),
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
                      _isOwnEpisode
                          ? s.back
                          : s.tr(
                              'Unlock • $coinsRequired Coins',
                              'Buka • $coinsRequired Koin',
                            ),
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
    final s = context.strings;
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
                s.tr('Episode Complete', 'Episode Selesai'),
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
                s.tr(
                  'You have finished this episode. Continue to the next episode or return to the series page.',
                  'Kamu sudah tamat episode ini. Teruskan ke episode berikutnya atau kembali ke daftar seri.',
                ),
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
                      label: Text(
                        s.tr('$_episodeLikeCount likes', '$_episodeLikeCount suka'),
                      ),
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
                      label: Text(s.tr('Comments', 'Komentar')),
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
                          icon: const Icon(
                            Icons.chevron_left_rounded,
                            size: 18,
                          ),
                          label: Text(s.tr('Prev Part', 'Part Sebelumnya')),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: t.textPrimary,
                            side: BorderSide(
                              color: t.border,
                              width: t.borderWidth,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                t.controlRadius,
                              ),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                        ),
                      ),
                    if (_prevEpisode != null && _nextEpisode != null)
                      const SizedBox(width: 10),
                    if (_nextEpisode != null)
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: _confirmNextEpisode,
                          icon: const Icon(
                            Icons.chevron_right_rounded,
                            size: 18,
                          ),
                          label: Text(s.tr('Next Episode', 'Episode Berikutnya')),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: t.surfaceAlt,
                            foregroundColor: t.textPrimary,
                            elevation: 0,
                            side: BorderSide(
                              color: t.border,
                              width: t.borderWidth,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                t.controlRadius,
                              ),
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
                  child: Text(
                    s.tr('Back to Series', 'Kembali ke Seri'),
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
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
    required this.isVerticalMode,
    required this.onToggleReadMode,
    this.onEpisodes,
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
  final bool isVerticalMode;
  final VoidCallback onToggleReadMode;
  final VoidCallback? onEpisodes;
  final VoidCallback onBack;
  final VoidCallback onRestart;
  final VoidCallback onMore;
  final VoidCallback onCloseMusic;

  @override
  Widget build(BuildContext context) {
    final t = tokens;
    final s = context.strings;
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
                          locked ? s.tr('PREVIEW', 'PRATINJAU') : 'EPISODE',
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
              if (onEpisodes != null) ...[
                _ChromeButton(
                  tokens: t,
                  icon: Icons.list_rounded,
                  onTap: onEpisodes!,
                ),
                const SizedBox(width: 6),
              ],
              _ChromeButton(
                tokens: t,
                icon: isVerticalMode
                    ? Icons.view_carousel_rounded
                    : Icons.view_day_rounded,
                onTap: onToggleReadMode,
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
    required this.viewsCount,
    required this.liked,
    required this.likeCount,
    required this.commentsCount,
    required this.bookmarked,
    required this.hasMusic,
    required this.musicActive,
    required this.isDarkReader,
    required this.onLike,
    required this.onComments,
    required this.onBookmark,
    required this.onShare,
    required this.onMusic,
    required this.onBrightness,
  });

  final AppThemeTokens tokens;
  final String pageLabel;
  final int percent;
  final double progressValue;
  final int viewsCount;
  final bool liked;
  final int likeCount;
  final int commentsCount;
  final bool bookmarked;
  final bool hasMusic;
  final bool musicActive;
  final bool isDarkReader;
  final VoidCallback onLike;
  final VoidCallback onComments;
  final VoidCallback onBookmark;
  final VoidCallback onShare;
  final VoidCallback onMusic;
  final VoidCallback onBrightness;

  @override
  Widget build(BuildContext context) {
    final t = tokens;
    final s = context.strings;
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
              Icon(
                Icons.visibility_outlined,
                size: 13,
                color: t.chromeForeground.withValues(alpha: 0.72),
              ),
              const SizedBox(width: 4),
              Text(
                '$viewsCount',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: t.chromeForeground.withValues(alpha: 0.78),
                ),
              ),
              const SizedBox(width: 10),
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
          const SizedBox(height: 12),
          // Unified Episode Engagement Bar (NO per-slide buttons)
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
              const SizedBox(width: 6),
              Expanded(
                child: _ReaderAction(
                  tokens: t,
                  icon: Icons.mode_comment_outlined,
                  label: '$commentsCount',
                  onTap: onComments,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _ReaderAction(
                  tokens: t,
                  icon: bookmarked
                      ? Icons.bookmark_rounded
                      : Icons.bookmark_border_rounded,
                  label: bookmarked
                      ? s.tr('Saved', 'Tersimpan')
                      : s.tr('Save', 'Simpan'),
                  active: bookmarked,
                  onTap: onBookmark,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _ReaderAction(
                  tokens: t,
                  icon: Icons.ios_share_rounded,
                  label: s.tr('Share', 'Bagikan'),
                  onTap: onShare,
                ),
              ),
              if (hasMusic) ...[
                const SizedBox(width: 6),
                _ChromeButton(
                  tokens: t,
                  icon: musicActive
                      ? Icons.music_note_rounded
                      : Icons.music_off_rounded,
                  onTap: onMusic,
                ),
              ],
              const SizedBox(width: 6),
              _ChromeButton(
                tokens: t,
                icon: isDarkReader
                    ? Icons.light_mode_rounded
                    : Icons.dark_mode_rounded,
                onTap: onBrightness,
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
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: foreground,
                    ),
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

class _ModernDockChip extends StatelessWidget {
  const _ModernDockChip({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
    this.activeColor,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  final Color? activeColor;

  @override
  Widget build(BuildContext context) {
    final fg = active ? (activeColor ?? Colors.white) : Colors.white;
    return Material(
      color: active
          ? (activeColor ?? Colors.white).withValues(alpha: 0.18)
          : Colors.white.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: fg),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModernDockIconButton extends StatelessWidget {
  const _ModernDockIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.active = false,
    this.activeColor,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  final Color? activeColor;

  @override
  Widget build(BuildContext context) {
    final fg = active ? (activeColor ?? Colors.white) : Colors.white;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: active
            ? (activeColor ?? Colors.white).withValues(alpha: 0.16)
            : Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(7),
            child: Icon(icon, size: 16, color: fg),
          ),
        ),
      ),
    );
  }
}
