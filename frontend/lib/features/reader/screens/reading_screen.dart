// reading_screen.dart
import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/auth_provider.dart';
import '../../../core/services/tracking_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/debouncer.dart';
import '../widgets/comment_drawer.dart';
import '../widgets/modern_phone_player.dart';
import '../widgets/music_player_widget.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../shared/widgets/report_dialog.dart';
import '../../../core/widgets/loading_screen.dart';

class ReadingScreen extends StatefulWidget {
  final int seriesId;
  final int episodeId;

  const ReadingScreen({
    super.key,
    required this.seriesId,
    required this.episodeId,
  });

  @override
  State<ReadingScreen> createState() => _ReadingScreenState();
}

class _ReadingScreenState extends State<ReadingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  /// Nomor halaman aktif untuk chrome baca. Sengaja ValueNotifier, bukan
  /// bagian dari setState: tiap geser halaman dulu membangun ulang seluruh
  /// Scaffold (PageView + gambar + kedua bar). Sekarang hanya chrome yang
  /// ikut rebuild, halaman gambar tetap utuh.
  final ValueNotifier<int> _pageIndex = ValueNotifier<int>(0);

  bool _showToolbar = true;
  bool _showMusicPlayer = true;

  /// Null = ikuti brightness aplikasi. Non-null = override lokal layar baca
  /// supaya pembaca bisa memilih terang/gelap tanpa mengubah tema global.
  Brightness? _readerBrightnessOverride;

  bool _isLoading = true;
  bool _isUnlocking = false;
  bool _isLocked = false;
  bool _isOwnEpisode = false;
  Map<String, dynamic>? _episode;
  List<dynamic> _pages = [];
  String _auType = 'classic';
  Map<String, dynamic> _phoneConfig = {};
  List<dynamic> _characters = [];
  dynamic _auScript;

  // Episode like state
  bool _isEpisodeLiked = false;
  int _episodeLikeCount = 0;

  // ─── Prefetch (dibuku di jendela sekitar halaman aktif) ───
  /// Halaman di DEPAN indeks aktif yang di-precache.
  static const int _prefetchAhead = 2;

  /// Halaman di BELAKANG indeks aktif yang ikut dijaga (satu-dua saja,
  /// sesuai arah baca).
  static const int _prefetchBehind = 1;

  /// Buku prefetch hanya mengingat indeks di sekitar jendela aktif; sisanya
  /// dibuang supaya sesi panjang tidak menumpuk Set tanpa batas. Bytes-nya
  /// tetap ada di disk cache, jadi halaman yang dijangkau ulang tidak
  /// diunduh lagi.
  static const int _prefetchRetention = _prefetchAhead + _prefetchBehind + 2;

  /// Lebar decode halaman baca. Rasio 2.0 dipertahankan dari implementasi lama
  /// (perkiraan devicePixelRatio) supaya ketajaman halaman komik tidak turun;
  /// halaman TIDAK pernah dikecilkan di bawah resolusi layar.
  static const double _pageDecodeRatio = 2.0;
  static const int _minPageDecodeWidth = 800;
  static const int _maxPageDecodeWidth = 1600;

  final Set<int> _prefetchedIndices = {};

  /// Diisi di [didChangeDependencies]; dipakai bersama oleh jalur precache dan
  /// jalur tampilan supaya kunci cache memorinya identik.
  int _pageDecodeWidth = _minPageDecodeWidth;

  /// URL musik episode, sudah di-resolve sekali saat data datang supaya chrome
  /// tidak merakit ulang URL tiap rebuild.
  String _musicUrl = '';

  // Action guards to prevent spam-clicking
  final ActionGuard _likeGuard = ActionGuard();
  final ActionGuard _unlockGuard = ActionGuard();

  // Satu request progress per jeda, bukan dua request tiap halaman.
  final Debouncer _progressDebouncer = Debouncer(
    delay: const Duration(milliseconds: 800),
  );
  int? _pendingPageIndex;
  int? _lastSavedPage;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _fetchEpisodePages();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextWidth = _computePageDecodeWidth();
    if (nextWidth != _pageDecodeWidth) {
      // Kunci cache memori mengikuti ResizeImage, jadi buku lama tidak lagi
      // valid: buang supaya precache berikutnya memakai lebar decode yang baru.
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
    _progressDebouncer.cancel();
    final pending = _pendingPageIndex;
    if (pending != null) {
      unawaited(_saveProgress(pending));
    }
    _pageController.dispose();
    _pageIndex.dispose();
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
          _pageIndex.value = _currentPage;
          if (_pages.isNotEmpty) {
            _prefetchAround(0);
          }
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

  /// Menyimpan progress halaman. Debounce di [_scheduleProgress] mencegah
  /// request ganda saat pembaca menggeser cepat.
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
    });
  }

  Future<bool> _confirmExit() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Keluar dari bacaan?'),
        content: const Text(
          'Jika keluar, saat dibuka lagi bacaan akan dimulai dari awal.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Lanjut Baca'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  Future<void> _requestExit() async {
    final leave = await _confirmExit();
    if (!mounted || !leave) return;
    Navigator.of(context).pop();
  }

  /// ─── Satu sumber kebenaran untuk URL + provider halaman baca ───
  ///
  /// Precache ([_prefetchAround]) dan tampilan ([_buildImagePage]) WAJIB lewat
  /// dua helper ini. Sebelumnya precache mengirim `CachedNetworkImageProvider`
  /// polos sementara tampilannya dibungkus `ResizeImage` (CachedNetworkImage
  /// dengan memCacheWidth membungkus provider-nya sendiri), sehingga kunci
  /// cache memorinya berbeda: bitmap full-res hasil precache tidak pernah
  /// dipakai PageView, tiap geser halaman decode ulang.
  String _pageUrlAt(int index) =>
      ApiService.getImageUrl(_pages[index]['image_path']);

  /// Provider persis seperti yang dibangun CachedNetworkImage di tampilan:
  /// provider dasar yang dibungkus ResizeImage dengan lebar decode sama.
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

  /// Batasi buku prefetch ke jendela kerja di sekitar indeks aktif.
  void _prunePrefetchBookkeeping(int index) {
    final keepFrom = index - _prefetchRetention;
    final keepTo = index + _prefetchRetention;
    _prefetchedIndices.removeWhere((i) => i < keepFrom || i > keepTo);
  }

  void _onPageChanged(int index) {
    _currentPage = index;
    // Hanya chrome yang rebuild — tidak lagi setState untuk seluruh layar.
    _pageIndex.value = index;
    if (index < _pages.length) {
      _prefetchAround(index);
      _scheduleProgress(index);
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
          backgroundColor: t.readerBackground,
          body: SafeArea(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _showToolbar = !_showToolbar),
              child: Stack(
                children: [
                  // ─── Konten Utama: AU Modern / Blok AU Klasik / PageView Gambar ───
                  if (!_isLocked &&
                      (_auType == 'modern' || _phoneConfig.isNotEmpty))
                    Padding(
                      padding: const EdgeInsets.only(top: 52, bottom: 56),
                      child: ModernPhonePlayer(
                        seriesId: widget.seriesId,
                        phoneConfig: _phoneConfig,
                        auScript: parseJsonMap(_auScript),
                        characters: _characters,
                      ),
                    )
                  else if (!_isLocked &&
                      _pages.isEmpty &&
                      _extractClassicBlocks().isNotEmpty)
                    ClassicAuBlockList(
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
                          musicUrl: _musicUrl,
                          musicTitle:
                              _episode!['music_title'] ?? 'Background Music',
                          onBack: _requestExit,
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
                            liked: _isEpisodeLiked,
                            likeCount: _episodeLikeCount,
                            hasMusic: hasMusic,
                            musicActive: _showMusicPlayer,
                            isDarkReader: isDarkReader,
                            onLike: _toggleEpisodeLike,
                            onComments: () =>
                                CommentDrawer.show(context, widget.episodeId),
                            onMusic: () => setState(
                              () => _showMusicPlayer = !_showMusicPlayer,
                            ),
                            onBrightness: _toggleReaderBrightness,
                          );
                        },
                      ),
                    ),

                  // Tombol kembali tetap ada saat chrome disembunyikan.
                  if (!_showToolbar)
                    Positioned(
                      top: 8,
                      left: 8,
                      child: SafeArea(
                        child: Material(
                          color: t.chromeBackground.withValues(alpha: 0.72),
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

  /// Label "3/24" di bar atas, dihitung dari indeks agar chrome bisa rebuild
  /// sendiri tanpa menyentuh layar.
  List<dynamic> _extractClassicBlocks() {
    final list = parseJsonList(_auScript);
    if (list.isNotEmpty) return list;
    final map = parseJsonMap(_auScript);
    if (map['blocks'] is List) return map['blocks'] as List;
    return const [];
  }

  String _pageLabel(int page, int total) =>
      page >= total ? 'Selesai' : '${page + 1}/$total';

  /// Teks + persentase progres bar bawah.
  ({String label, double progressValue, int percent}) _pageMetrics(
    int page,
    int total,
  ) {
    final atEnd = page >= total;
    final progressValue = total == 0 ? 1.0 : (atEnd ? 1.0 : (page + 1) / total);
    return (
      label: atEnd
          ? (_isLocked ? 'Pratinjau selesai' : 'Episode selesai')
          : 'Halaman ${page + 1} dari $total',
      progressValue: progressValue,
      percent: (progressValue * 100).round(),
    );
  }

  Widget _buildImagePage(int index) {
    // URL + lebar decode dari helper yang sama dengan jalur precache, supaya
    // halaman yang sudah di-precache langsung mengenai cache memori.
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
                ? 'Ini episode premium milikmu (harga $coinsRequired Koin). Kamu tidak bisa membeli episode sendiri — gunakan akun Reader lain untuk mengujinya.'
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
                  : (_isUnlocking ? null : _unlockEpisode),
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
    required this.musicUrl,
    required this.musicTitle,
    required this.onBack,
    required this.onMore,
    required this.onCloseMusic,
  });

  final AppThemeTokens tokens;
  final String title;
  final String pageLabel;
  final bool locked;
  final bool hasMusic;
  final bool showMusic;
  final String musicUrl;
  final String musicTitle;
  final VoidCallback onBack;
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
                icon: Icons.more_horiz_rounded,
                onTap: onMore,
              ),
            ],
          ),
          if (hasMusic && showMusic)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: MusicPlayerWidget(
                musicUrl: musicUrl,
                musicTitle: musicTitle,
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
