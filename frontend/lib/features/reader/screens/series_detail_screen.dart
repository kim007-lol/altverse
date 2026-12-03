import '../../../core/utils/safe_https_url.dart';
// series_detail_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:provider/provider.dart';
import 'author_profile_screen.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/auth_provider.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/utils/debouncer.dart';
import '../../shared/widgets/guest_auth_prompt.dart';
import '../../shared/widgets/report_dialog.dart';
import '../widgets/add_to_folder_sheet.dart';
import '../widgets/comment_drawer.dart';
import '../../author/studio/classic_fase5_reader_logic.dart';
import 'reading_screen.dart';
import 'wallet_screen.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/pop_panel.dart';
import '../../../core/widgets/loading_screen.dart';

class SeriesDetailScreen extends StatefulWidget {
  final int seriesId;

  const SeriesDetailScreen({super.key, required this.seriesId});

  @override
  State<SeriesDetailScreen> createState() => _SeriesDetailScreenState();
}

class _SeriesDetailScreenState extends State<SeriesDetailScreen> {
  bool _isLoading = true;
  bool _hasError = false;
  Map<String, dynamic>? _series;
  bool _isLiked = false;
  bool _isBookmarked = false;
  bool _isFollowing = false;
  bool _synopsisExpanded = false;

  // Paginated episodes state
  final List<Map<String, dynamic>> _episodes = [];
  bool _isLoadingEpisodes = false;
  bool _hasMoreEpisodes = true;
  int _episodePage = 1;
  int _episodeTabIndex = 0; // 0 = Episode List, 1 = Masterlist & Cast
  ClassicMasterlistData? _masterlist;
  Set<int>? _unlockedIdsFallback;

  // Action guards
  final ActionGuard _likeGuard = ActionGuard();
  final ActionGuard _bookmarkGuard = ActionGuard();
  final ActionGuard _followGuard = ActionGuard();

  @override
  void initState() {
    super.initState();
    _seedFromCache();
    _fetchSeries();
    _fetchMasterlist();
    if (_episodes.isEmpty) {
      _loadEpisodes();
    }
  }

  Future<void> _fetchMasterlist() async {
    try {
      final res = await ApiService.get(ApiEndpoints.readerSeriesMasterlist(widget.seriesId));
      if (mounted && res.success && res.payload is Map) {
        setState(() {
          _masterlist = parseClassicMasterlist(Map<String, dynamic>.from(res.payload as Map));
        });
      }
    } catch (_) {}
  }

  void _seedFromCache() {
    final cachedSeries = ApiService.getCached(ApiEndpoints.seriesDetail(widget.seriesId));
    if (cachedSeries != null && cachedSeries.success && cachedSeries.payload is Map) {
      final data = Map<String, dynamic>.from(cachedSeries.payload as Map);
      _series = data;
      _isLiked = data['is_liked'] ?? false;
      _isBookmarked = data['is_bookmarked'] ?? false;
      _isFollowing = data['is_following'] ?? false;
      _isLoading = false;
      _hasError = false;
    }
    final cachedEps = ApiService.getCached(
      'reader/series/${widget.seriesId}/episodes',
      queryParams: const {'page': '1'},
    );
    if (cachedEps != null && cachedEps.success && cachedEps.data is Map) {
      final data = cachedEps.data as Map;
      final List items = data['data'] ?? [];
      final int lastPage = (data['meta'] as Map?)?['last_page'] ?? 1;
      _episodes
        ..clear()
        ..addAll(items.whereType<Map>().map((e) => Map<String, dynamic>.from(e)));
      _hasMoreEpisodes = 1 < lastPage;
      _episodePage = 2;
    }
  }

  Future<void> _fetchSeries() async {
    try {
      final res = await ApiService.get(ApiEndpoints.seriesDetail(widget.seriesId));
      if (res.success && res.payload is Map) {
        final data = Map<String, dynamic>.from(res.payload as Map);
        if (mounted) {
          setState(() {
            _series = data;
            _isLiked = data['is_liked'] ?? false;
            _isBookmarked = data['is_bookmarked'] ?? false;
            _isFollowing = data['is_following'] ?? false;
            _isLoading = false;
            _hasError = false;
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _isLoading = false;
            if (_series == null) _hasError = true;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          if (_series == null) _hasError = true;
        });
      }
    }
  }

  Future<void> _loadEpisodes() async {
    if (_isLoadingEpisodes || !_hasMoreEpisodes) return;
    setState(() => _isLoadingEpisodes = true);

    try {
      final res = await ApiService.get(
        'reader/series/${widget.seriesId}/episodes',
        queryParams: {'page': '$_episodePage'},
      );
      if (res.success && mounted) {
        final data = res.data;
        final List items = data['data'] ?? [];
        final int lastPage = (data['meta'] as Map?)?['last_page'] ?? 1;
        final mapped = items.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        await _ensureUnlockFallbackFlags(mapped);
        if (!mounted) return;
        setState(() {
          _episodes.addAll(mapped);
          _hasMoreEpisodes = _episodePage < lastPage;
          _episodePage++;
          _isLoadingEpisodes = false;
        });
      } else {
        if (mounted) setState(() => _isLoadingEpisodes = false);
      }
    } catch (e) {
      if (mounted) setState(() => _isLoadingEpisodes = false);
    }
  }

  Future<void> _ensureUnlockFallbackFlags(List<Map<String, dynamic>> eps) async {
    final needsFallback = eps.any(
      (ep) => !ep.containsKey('is_unlocked') && (num.tryParse('${ep['price_coins'] ?? 0}') ?? 0) > 0,
    );
    if (!needsFallback) {
      for (final ep in eps) {
        if (!ep.containsKey('is_unlocked')) {
          ep['is_unlocked'] = true;
        }
      }
      return;
    }
    if (_unlockedIdsFallback == null) {
      final fetched = <int>{};
      try {
        final res = await ApiService.get(ApiEndpoints.unlockedEpisodes, queryParams: const {'per_page': '100'});
        if (res.success && res.data is Map) {
          final rawList = (res.data as Map)['data'];
          if (rawList is List) {
            for (final item in rawList) {
              if (item is Map) {
                final epId = int.tryParse('${item['episode_id'] ?? item['id'] ?? ''}');
                if (epId != null && epId > 0) fetched.add(epId);
              }
            }
          }
        }
      } catch (_) {}
      _unlockedIdsFallback = fetched;
    }
    final unlockedSet = _unlockedIdsFallback!;
    for (final ep in eps) {
      if (!ep.containsKey('is_unlocked')) {
        final price = num.tryParse('${ep['price_coins'] ?? 0}') ?? 0;
        final epId = int.tryParse('${ep['id'] ?? ''}');
        final unlocked = price <= 0 || (epId != null && unlockedSet.contains(epId));
        ep['is_unlocked'] = unlocked;
        ep['is_locked'] = !unlocked;
      }
    }
  }

  // ─── Toggle Like ───
  /// Menyukai seri. Like bersifat permanen: sekali ditekan, tombol terkunci
  /// dan tidak bisa dibatalkan. Panggilan kedua tidak pernah mengirim request,
  /// sehingga tidak ada risiko "like kedua malah jadi unlike" seperti sebelumnya.
  Future<void> _toggleLike() async {
    if (!requireAuthForAction(context, actionEn: 'like this series', actionId: 'menyukai seri ini')) {
      return;
    }
    if (_series == null) return;
    if (_isLiked) return; // sudah di-like: tombol terkunci

    _likeGuard.run(() async {
      final oldCount = _series!['total_likes'] ?? 0;
      setState(() {
        _isLiked = true;
        _series!['total_likes'] = oldCount + 1;
      });
      try {
        final res = await ApiService.post(ApiEndpoints.likeToggle(widget.seriesId), body: {});
        if (res.success) {
          final data = res.payload;
          if (mounted) {
            setState(() {
              // Backend memutuskan keadaan akhir; 'created' false berarti user
              // memang sudah pernah menyukai seri ini sebelumnya.
              _isLiked = data['liked'] ?? true;
              _series!['total_likes'] = data['total_likes'] ?? _series!['total_likes'];
            });
          }
        } else {
          // Gagal: kembalikan ke keadaan semula supaya tidak menipu pembaca.
          if (mounted) {
            setState(() {
              _isLiked = false;
              _series!['total_likes'] = oldCount;
            });
          }
        }
      } catch (_) {
        if (mounted) {
          setState(() {
            _isLiked = false;
            _series!['total_likes'] = oldCount;
          });
        }
      }
    });
  }

  // ─── Toggle Bookmark ───
  Future<void> _toggleBookmark() async {
    if (!requireAuthForAction(context, actionEn: 'save bookmarks', actionId: 'menyimpan bookmark')) {
      return;
    }
    if (_series == null) return;
    _bookmarkGuard.run(() async {
      final was = _isBookmarked;
      setState(() => _isBookmarked = !was);
      try {
        final s = AppStrings.current;
        final res = await ApiService.post(ApiEndpoints.bookmarkToggle(widget.seriesId), body: {});
        if (res.success && mounted) {
          final data = res.payload;
          setState(() => _isBookmarked = data['bookmarked'] ?? !was);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                _isBookmarked
                    ? s.tr('Bookmark added', 'Bookmark ditambahkan')
                    : s.tr('Bookmark removed', 'Bookmark dihapus'),
              ),
              duration: const Duration(seconds: 1),
            ),
          );
        } else if (mounted) {
          setState(() => _isBookmarked = was);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(s.tr('Failed to update bookmark', 'Gagal mengubah bookmark')),
              backgroundColor: Colors.red,
            ),
          );
        }
      } catch (_) {
        if (mounted) {
          setState(() => _isBookmarked = was);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                AppStrings.current.tr('Error: failed to update bookmark', 'Error: gagal mengubah bookmark'),
              ),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    });
  }

  // ─── Toggle Follow Author ───
  Future<void> _toggleFollow() async {
    if (!requireAuthForAction(context, actionEn: 'follow creators', actionId: 'mengikuti kreator')) {
      return;
    }
    if (_series == null) return;
    _followGuard.run(() async {
      final authorId = _series!['author']?['id'];
      if (authorId == null) return;
      final was = _isFollowing;
      final prevCount =
          (_series!['followers_count'] as num?)?.toInt() ??
          (_series!['author']?['followers_count'] as num?)?.toInt() ??
          0;
      final nextCount = !was ? prevCount + 1 : (prevCount > 0 ? prevCount - 1 : 0);
      setState(() {
        _isFollowing = !was;
        _series!['followers_count'] = nextCount;
        if (_series!['author'] is Map) {
          (_series!['author'] as Map)['followers_count'] = nextCount;
        }
      });
      try {
        final res = await ApiService.post(ApiEndpoints.followToggle(authorId), body: {});
        if (res.success) {
          final data = res.payload;
          if (mounted) {
            setState(() {
              _isFollowing = data['following'] ?? _isFollowing;
              _series!['is_following'] = _isFollowing;
            });
          }
        } else {
          if (mounted) {
            setState(() {
              _isFollowing = was;
              _series!['followers_count'] = prevCount;
              if (_series!['author'] is Map) {
                (_series!['author'] as Map)['followers_count'] = prevCount;
              }
            });
          }
        }
      } catch (_) {
        if (mounted) {
          setState(() {
            _isFollowing = was;
            _series!['followers_count'] = prevCount;
            if (_series!['author'] is Map) {
              (_series!['author'] as Map)['followers_count'] = prevCount;
            }
          });
        }
      }
    });
  }

  // ─── Support / Donate ───
  void _showSupportDialog() {
    if (!requireAuthForAction(
      context,
      actionEn: 'support creators with coins',
      actionId: 'mendukung kreator dengan koin',
    )) {
      return;
    }
    if (_series == null) return;
    final authorId = _series!['author']?['id'];
    final authorName = _series!['author']?['pen_name'] ?? _series!['author']?['name'] ?? 'Author';
    if (authorId == null) return;

    final amountController = TextEditingController(text: '10');
    final tokens = AppTheme.tokensOf(context);
    final s = context.strings;
    final authCoins = (context.read<AuthProvider>().user?['coins'] as num?)?.toInt();
    final seriesCoins = (_series?['user_coins'] as num?)?.toInt();
    final userCoins = authCoins ?? seriesCoins ?? 0;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final parsedAmount = int.tryParse(amountController.text) ?? 0;
          final insufficient = parsedAmount > 0 && userCoins < parsedAmount;
          return Dialog(
            backgroundColor: Colors.transparent,
            child: PopPanel(
              color: tokens.surface,
              borderRadius: tokens.cardRadius + 4,
              padding: const EdgeInsets.all(20),
              shadowOffset: const Offset(4, 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: tokens.accentSecondary,
                          borderRadius: BorderRadius.circular(tokens.controlRadius),
                          border: Border.all(color: tokens.border, width: tokens.borderWidth),
                        ),
                        child: Icon(Icons.volunteer_activism_rounded, color: tokens.textPrimary, size: 20),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          s.tr('Support $authorName', 'Dukung $authorName'),
                          style: TextStyle(
                            fontFamily: tokens.displayFamily,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: tokens.textPrimary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    s.tr(
                      'Send coins as appreciation and support for this author!',
                      'Kirim koin sebagai apresiasi dan dukungan untuk author ini!',
                    ),
                    style: TextStyle(fontFamily: AppTheme.bodyFontFamily, fontSize: 13, color: tokens.textSecondary),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    s.tr('Your coin balance: $userCoins Coins', 'Saldo koinmu: $userCoins Koin'),
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: tokens.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: amountController,
                    onChanged: (_) => setDialogState(() {}),
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                      color: tokens.textPrimary,
                    ),
                    decoration: InputDecoration(
                      labelText: s.tr('Coin Amount', 'Jumlah Koin'),
                      labelStyle: TextStyle(fontFamily: AppTheme.bodyFontFamily, color: tokens.textSecondary),
                      prefixIcon: Icon(Icons.monetization_on_rounded, color: tokens.accent),
                      filled: true,
                      fillColor: tokens.surfaceAlt,
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(tokens.controlRadius),
                        borderSide: BorderSide(color: tokens.border, width: tokens.borderWidth),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(tokens.controlRadius),
                        borderSide: BorderSide(color: tokens.accent, width: tokens.borderWidth + 0.5),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [5, 10, 25, 50, 100].map((amt) {
                      return GestureDetector(
                        onTap: () => setDialogState(() => amountController.text = '$amt'),
                        child: PopTag(
                          label: s.tr('$amt COINS', '$amt KOIN'),
                          icon: Icons.monetization_on_rounded,
                          backgroundColor: tokens.surfaceAlt,
                          textColor: tokens.textPrimary,
                          fontSize: 10,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        ),
                      );
                    }).toList(),
                  ),
                  if (insufficient) ...[
                    const SizedBox(height: 10),
                    Text(
                      s.tr(
                        'You need ${parsedAmount - userCoins} more Coins. Please top up first.',
                        'Saldo koin kurang ${parsedAmount - userCoins} Koin. Silakan top-up dahulu.',
                      ),
                      style: const TextStyle(color: Colors.red, fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ],
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: PopButton(
                          text: s.cancel,
                          backgroundColor: tokens.surfaceAlt,
                          foregroundColor: tokens.textPrimary,
                          height: 44,
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: PopButton(
                          text: insufficient ? s.tr('Top Up Coins', 'Top-Up Koin') : s.tr('Send', 'Kirim'),
                          icon: insufficient ? Icons.add_card_rounded : Icons.send_rounded,
                          backgroundColor: tokens.accent,
                          height: 44,
                          onPressed: () async {
                            if (insufficient) {
                              Navigator.pop(ctx);
                              Navigator.push(context, MaterialPageRoute(builder: (_) => const WalletScreen()));
                              return;
                            }
                            final amount = int.tryParse(amountController.text) ?? 0;
                            if (amount <= 0) return;
                            Navigator.pop(ctx);
                            _sendTip(authorId, amount);
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _sendTip(int authorId, int amount) async {
    final s = AppStrings.current;
    try {
      final res = await ApiService.post(ApiEndpoints.tip, body: {'author_id': authorId, 'amount': amount});
      if (res.success && mounted) {
        await context.read<AuthProvider>().refreshProfile();
      }
      if (mounted) {
        final rawSuccess = res.data is Map ? res.data['message']?.toString() : null;
        final msg = res.success
            ? (rawSuccess != null && rawSuccess.isNotEmpty
                  ? AppStrings.translateServerMessage(rawSuccess, ApiService.languageCode)
                  : s.tr('Tip sent successfully!', 'Tip berhasil dikirim!'))
            : res.message;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(msg), backgroundColor: res.success ? Colors.green : Colors.red));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(s.tr('Failed to send tip', 'Gagal mengirim tip')), backgroundColor: Colors.red),
        );
      }
    }
  }

  // ─── Episode Tap Handler ───
  void _onEpisodeTap(Map<String, dynamic> ep, bool isLocked, bool isOwnSeries, int coinPrice) {
    if (isOwnSeries && ep['is_premium'] == true) {
      // Author tapping own premium episode - navigate directly (they have free access via ReadingScreen)
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ReadingScreen(seriesId: widget.seriesId, episodeId: ep['id']),
        ),
      );
      return;
    }

    if (!isLocked) {
      // Free or already unlocked - navigate directly
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ReadingScreen(seriesId: widget.seriesId, episodeId: ep['id']),
        ),
      );
      return;
    }

    // Locked - show unlock dialog
    // The series payload has no user_coins field in the current API, so prefer
    // the authenticated wallet balance and fall back to the series payload.
    final authCoins = (context.read<AuthProvider>().user?['coins'] as num?)?.toInt();
    final seriesCoins = (_series?['user_coins'] as num?)?.toInt();
    final userCoins = authCoins ?? seriesCoins ?? 0;
    final hasEnough = userCoins >= coinPrice;
    final episodeTitle = ep['title'] ?? 'Episode ${ep['episode_number']}';
    final tokens = AppTheme.tokensOf(context);
    final s = context.strings;

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        child: PopPanel(
          color: tokens.surface,
          borderRadius: tokens.cardRadius + 4,
          padding: const EdgeInsets.all(20),
          shadowOffset: const Offset(4, 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: tokens.accentSecondary,
                      borderRadius: BorderRadius.circular(tokens.controlRadius),
                      border: Border.all(color: tokens.border, width: tokens.borderWidth),
                    ),
                    child: Icon(Icons.lock_rounded, color: tokens.textPrimary, size: 20),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      s.tr('Unlock Premium Episode', 'Buka Episode Premium'),
                      style: TextStyle(
                        fontFamily: tokens.displayFamily,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: tokens.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              PopPanel(
                color: tokens.surfaceAlt,
                borderRadius: tokens.cardRadius,
                padding: const EdgeInsets.all(16),
                shadowOffset: const Offset(2, 2),
                child: Column(
                  children: [
                    Text(
                      episodeTitle,
                      style: TextStyle(
                        fontFamily: tokens.displayFamily,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: tokens.textPrimary,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    PopTag(
                      label: s.tr('$coinPrice COINS', '$coinPrice KOIN'),
                      icon: Icons.monetization_on_rounded,
                      backgroundColor: tokens.accentSecondary,
                      textColor: tokens.textPrimary,
                      fontSize: 13,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.account_balance_wallet_rounded, size: 16, color: tokens.textSecondary),
                  const SizedBox(width: 6),
                  Text(
                    s.tr('Your balance: $userCoins Coins', 'Saldo kamu: $userCoins Koin'),
                    style: TextStyle(
                      fontFamily: AppTheme.bodyFontFamily,
                      fontSize: 13,
                      color: hasEnough ? tokens.textSecondary : tokens.accent,
                      fontWeight: hasEnough ? FontWeight.normal : FontWeight.w700,
                    ),
                  ),
                ],
              ),
              if (!hasEnough) ...[
                const SizedBox(height: 8),
                Text(
                  s.tr('Insufficient coins! Please top up first.', 'Koin tidak cukup! Silakan top-up terlebih dahulu.'),
                  style: TextStyle(
                    fontFamily: AppTheme.bodyFontFamily,
                    fontSize: 12,
                    color: tokens.accent,
                    fontWeight: FontWeight.w600,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: PopButton(
                      text: s.cancel,
                      backgroundColor: tokens.surfaceAlt,
                      foregroundColor: tokens.textPrimary,
                      height: 44,
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: PopButton(
                      text: hasEnough ? s.tr('Unlock & Read', 'Buka & Baca') : s.tr('Top Up Coins', 'Top-Up Koin'),
                      icon: hasEnough ? Icons.lock_open_rounded : Icons.account_balance_wallet_rounded,
                      backgroundColor: tokens.accent,
                      foregroundColor: AppTheme.onColor(tokens.accent),
                      height: 44,
                      onPressed: () {
                        Navigator.pop(ctx);
                        if (hasEnough) {
                          _performUnlock(ep['id'], coinPrice);
                        } else {
                          Navigator.push(context, MaterialPageRoute(builder: (_) => const WalletScreen()));
                        }
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _performUnlock(int episodeId, int coinPrice) async {
    final s = AppStrings.current;
    // Show loading
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final res = await ApiService.post(ApiEndpoints.episodeUnlock(episodeId), body: {});

      if (!mounted) return;
      Navigator.pop(context); // close loading

      if (res.success) {
        // Update local user_coins
        setState(() {
          _series?['user_coins'] = (_series?['user_coins'] ?? 0) - coinPrice;
          // Mark episode as unlocked in local _episodes state
          for (var ep in _episodes) {
            if (ep['id'] == episodeId) {
              ep['is_unlocked'] = true;
              break;
            }
          }
        });

        // Refresh AuthProvider coins
        if (mounted) {
          context.read<AuthProvider>().refreshProfile();
        }

        final rawMsg = res.data is Map ? res.data['message']?.toString() : null;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              rawMsg != null && rawMsg.isNotEmpty
                  ? AppStrings.translateServerMessage(rawMsg, ApiService.languageCode)
                  : s.tr('Episode unlocked!', 'Episode berhasil dibuka!'),
            ),
            backgroundColor: Colors.green,
          ),
        );

        // Navigate to reading screen
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ReadingScreen(seriesId: widget.seriesId, episodeId: episodeId),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res.message), backgroundColor: Colors.red));
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context); // close loading
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(s.tr('Failed to unlock episode. Please try again.', 'Gagal membuka episode. Coba lagi.')),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _shareSeries() {
    if (_series == null) return;
    final s = AppStrings.current;
    final title = (_series!['title'] ?? 'Series').toString();
    final url = ApiConstants.seriesShareUrl(_series!['slug'], fallbackId: widget.seriesId);
    // ignore: deprecated_member_use
    Share.share(s.tr('Read "$title" on AltVerse!\n$url', 'Baca "$title" di AltVerse!\n$url'), subject: title);
  }

  // ─── Helpers ───
  String _formatCount(dynamic count) {
    final n = count is int ? count : int.tryParse(count.toString()) ?? 0;
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
    return n.toString();
  }

  /// Determines the label, badge, subtitle, icon, and color for a given source URL
  ({String badge, String label, String subtitle, String cta, IconData icon, Color color}) _getSourceInfo(
    String url,
    AppStrings s,
  ) {
    final lower = url.toLowerCase();
    if (lower.contains('wattpad')) {
      return (
        badge: s.tr('AVAILABLE ON WATTPAD', 'TERSEDIA DI WATTPAD'),
        label: s.tr('Read Reference Work on Wattpad', 'Baca Karya Referensi di Wattpad'),
        subtitle: s.tr(
          'This series includes an official link to the creator\'s Wattpad work',
          'Series ini memiliki tautan resmi ke karya Wattpad kreator',
        ),
        cta: s.tr('Open Wattpad', 'Buka Wattpad'),
        icon: Icons.auto_stories_rounded,
        color: const Color(0xFFFF6122),
      );
    } else if (lower.contains('docs.google.com')) {
      return (
        badge: s.tr('REFERENCE DOCUMENT', 'DOKUMEN REFERENSI'),
        label: s.tr('Open Story Document (Google Docs)', 'Buka Dokumen Cerita (Google Docs)'),
        subtitle: s.tr('Creator\'s script or story reference link', 'Tautan naskah / referensi cerita dari kreator'),
        cta: s.tr('Open Docs', 'Buka Docs'),
        icon: Icons.description_outlined,
        color: const Color(0xFF4285F4),
      );
    } else if (lower.contains('twitter.com') || lower.contains('x.com')) {
      return (
        badge: s.tr('ORIGINAL AU THREAD', 'THREAD AU ASLI'),
        label: s.tr('View AU Thread on X / Twitter', 'Lihat Thread AU di X / Twitter'),
        subtitle: s.tr('Creator\'s reference story thread link', 'Tautan utas cerita referensi dari kreator'),
        cta: s.tr('Open Thread', 'Buka Thread'),
        icon: Icons.alternate_email_rounded,
        color: const Color(0xFF1DA1F2),
      );
    } else if (lower.contains('medium.com')) {
      return (
        badge: s.tr('REFERENCE ARTICLE', 'ARTIKEL REFERENSI'),
        label: s.tr('Read on Medium', 'Baca di Medium'),
        subtitle: s.tr('Creator\'s reference article link', 'Tautan tulisan referensi dari kreator'),
        cta: s.tr('Open Medium', 'Buka Medium'),
        icon: Icons.article_outlined,
        color: const Color(0xFF00AB6C),
      );
    } else {
      return (
        badge: s.tr('STORY REFERENCE LINK', 'LINK REFERENSI CERITA'),
        label: s.tr('Open Reference Link', 'Buka Tautan Karya / Referensi'),
        subtitle: s.tr(
          'The creator included an external reference link for this series',
          'Kreator mencantumkan link referensi eksternal untuk series ini',
        ),
        cta: s.tr('Open Link', 'Buka Link'),
        icon: Icons.link_rounded,
        color: const Color(0xFFD97706),
      );
    }
  }

  Future<void> _launchSourceUrl(String rawUrl) async {
    if (!await safeLaunchHttpsUrl(rawUrl) && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppStrings.current.tr('Unable to open HTTPS link.', 'Tautan HTTPS tidak dapat dibuka.')),
        ),
      );
    }
  }

  Widget _buildSourceLinkButton(String url, ThemeData theme, AppThemeTokens tokens, AppStrings s) {
    final info = _getSourceInfo(url, s);
    final normalized = url.startsWith('http://') || url.startsWith('https://') ? url : 'https://$url';
    final hostLabel = Uri.tryParse(normalized)?.host.replaceFirst('www.', '') ?? url;

    return GestureDetector(
      key: const Key('series-source-url-card'),
      onTap: () => _launchSourceUrl(url),
      child: PopPanel(
        borderRadius: tokens.cardRadius,
        padding: const EdgeInsets.all(14),
        shadowOffset: const Offset(3, 3),
        backgroundColor: tokens.surface,
        borderColor: info.color.withValues(alpha: 0.55),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: info.color.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: info.color.withValues(alpha: 0.35)),
              ),
              child: Icon(info.icon, color: info.color, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(color: info.color, borderRadius: BorderRadius.circular(6)),
                        child: Text(
                          info.badge,
                          style: TextStyle(
                            fontFamily: tokens.displayFamily,
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.4,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          hostLabel,
                          style: TextStyle(
                            fontFamily: tokens.fontFamily,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: tokens.textSecondary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    info.label,
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: tokens.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    info.subtitle,
                    style: TextStyle(
                      fontFamily: tokens.fontFamily,
                      fontSize: 11.5,
                      color: tokens.textSecondary,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              decoration: BoxDecoration(color: info.color, borderRadius: BorderRadius.circular(10)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    info.cta,
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.open_in_new_rounded, size: 14, color: Colors.white),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    if (_isLoading) {
      return const LoadingScreen();
    }
    if (_hasError || _series == null) {
      return Scaffold(
        appBar: AppBar(title: Text(s.tr('Error', 'Kesalahan'))),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.error_outline, size: 48, color: Colors.grey[400]),
              const SizedBox(height: 12),
              Text(s.tr('Failed to load series', 'Gagal memuat seri')),
              const SizedBox(height: 8),
              ElevatedButton(
                onPressed: () {
                  setState(() {
                    _isLoading = true;
                    _hasError = false;
                  });
                  _fetchSeries();
                },
                child: Text(s.retry),
              ),
            ],
          ),
        ),
      );
    }

    final theme = Theme.of(context);
    final tokens = AppTheme.tokensOf(context);
    final String coverUrl = ApiService.getImageUrl(_series!['cover_url']);
    final episodes = _episodes;
    final author = _series!['author'] ?? {};
    final authorName = author['pen_name'] ?? author['name'] ?? s.roleAuthorTitle;
    final authorAvatar = author['author_avatar_url'] != null
        ? ApiService.getImageUrl(author['author_avatar_url'])
        : null;
    final synopsis = _series!['synopsis'] ?? s.tr('No synopsis available.', 'Sinopsis belum tersedia.');
    final genre = _series!['genre'] ?? '';
    final ageRating = _series!['age_rating'] ?? '';
    final String auType = (_series!['au_type'] ?? 'classic').toString().toLowerCase();
    final bool isModern = auType == 'modern';
    final followersCount = _series!['followers_count'] ?? author['followers_count'] ?? 0;

    // Check if current user is the author of this series or browsing in author mode
    final authProvider = context.watch<AuthProvider>();
    final currentUserId = authProvider.user?['id'];
    final isOwnSeries = currentUserId != null && author['id'] == currentUserId;
    final canFollowAsReader = !authProvider.isLoggedIn || authProvider.role == 'reader';

    return Scaffold(
      backgroundColor: tokens.background,
      body: CustomScrollView(
        slivers: [
          // ═══════════════════════════════════════
          // TOP BAR: Back | Cover Hero | Menu
          // ═══════════════════════════════════════
          SliverAppBar(
            expandedHeight: 300,
            pinned: true,
            stretch: true,
            backgroundColor: tokens.surface,
            foregroundColor: tokens.textPrimary,
            leading: Padding(
              padding: const EdgeInsets.all(8.0),
              child: PopPanel(
                borderRadius: 20,
                padding: EdgeInsets.zero,
                shadowOffset: const Offset(2, 2),
                color: tokens.surface.withAlpha(230),
                child: IconButton(
                  icon: Icon(Icons.arrow_back_rounded, color: tokens.textPrimary, size: 20),
                  onPressed: () => Navigator.maybePop(context),
                  tooltip: s.back,
                ),
              ),
            ),
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  // Cover big
                  coverUrl.isEmpty
                      ? Container(
                          color: tokens.surfaceAlt,
                          child: Icon(Icons.auto_stories_rounded, size: 64, color: tokens.textSecondary),
                        )
                      : CachedNetworkImage(
                          imageUrl: coverUrl,
                          memCacheWidth: 800,
                          fit: BoxFit.cover,
                          placeholder: (ctx1, url1) => Container(color: tokens.surfaceAlt),
                          errorWidget: (ctx2, url2, err) => Container(
                            color: tokens.surfaceAlt,
                            child: Icon(Icons.auto_stories_rounded, size: 64, color: tokens.textSecondary),
                          ),
                        ),
                  // Comic contrast gradient overlay
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.black.withAlpha(80), Colors.transparent, Colors.black.withAlpha(210)],
                        stops: const [0.0, 0.45, 1.0],
                      ),
                    ),
                  ),
                  // Cover Title in Hero when scrolled up
                  Positioned(
                    left: 20,
                    right: 20,
                    bottom: 16,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (genre.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: PopTag(
                              label: genre.split(',').first.trim().toUpperCase(),
                              backgroundColor: tokens.accentSecondary,
                              textColor: tokens.textPrimary,
                              fontSize: 9.5,
                            ),
                          ),
                        Text(
                          _series!['title'] ?? '',
                          style: TextStyle(
                            fontFamily: tokens.displayFamily,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                            color: Colors.white,
                            shadows: const [Shadow(color: Colors.black, offset: Offset(1.5, 1.5), blurRadius: 0)],
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 6, top: 6, bottom: 6),
                child: PopPanel(
                  borderRadius: 20,
                  padding: EdgeInsets.zero,
                  shadowOffset: const Offset(2, 2),
                  color: tokens.surface.withAlpha(230),
                  child: IconButton(
                    icon: Icon(
                      Icons.create_new_folder_outlined,
                      color: tokens.textPrimary,
                      size: 20,
                    ),
                    onPressed: () => AddToFolderSheet.show(
                      context,
                      seriesId: widget.seriesId,
                      title: _series?['title']?.toString() ?? s.tr('Untitled', 'Tanpa Judul'),
                      coverUrl: _series?['cover_url']?.toString(),
                    ),
                    tooltip: s.tr('Save to Folder', 'Simpan ke Folder'),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 6, top: 6, bottom: 6),
                child: PopPanel(
                  borderRadius: 20,
                  padding: EdgeInsets.zero,
                  shadowOffset: const Offset(2, 2),
                  color: tokens.surface.withAlpha(230),
                  child: IconButton(
                    icon: Icon(
                      _isBookmarked ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                      color: _isBookmarked ? tokens.accent : tokens.textPrimary,
                      size: 20,
                    ),
                    onPressed: _toggleBookmark,
                    tooltip: s.tr('Bookmark', 'Bookmark'),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 12, top: 6, bottom: 6),
                child: PopPanel(
                  borderRadius: 20,
                  padding: EdgeInsets.zero,
                  shadowOffset: const Offset(2, 2),
                  color: tokens.surface.withAlpha(230),
                  child: PopupMenuButton<String>(
                    icon: Icon(Icons.more_vert_rounded, color: tokens.textPrimary, size: 20),
                    color: tokens.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(tokens.cardRadius),
                      side: BorderSide(color: tokens.border, width: tokens.borderWidth),
                    ),
                    onSelected: (val) {
                      if (val == 'share') _shareSeries();
                      if (val == 'report') {
                        if (!requireAuthForAction(context, actionEn: 'report content', actionId: 'melaporkan konten')) {
                          return;
                        }
                        ReportDialog.show(context, targetType: 'series', targetId: widget.seriesId);
                      }
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'share',
                        child: Row(
                          children: [
                            Icon(Icons.share_rounded, size: 18, color: tokens.textPrimary),
                            const SizedBox(width: 10),
                            Text(
                              s.share,
                              style: TextStyle(fontFamily: AppTheme.bodyFontFamily, color: tokens.textPrimary),
                            ),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'report',
                        child: Row(
                          children: [
                            Icon(Icons.flag_outlined, size: 18, color: tokens.accent),
                            const SizedBox(width: 10),
                            Text(
                              s.tr('Report', 'Laporkan'),
                              style: TextStyle(fontFamily: AppTheme.bodyFontFamily, color: tokens.accent),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          // ═══════════════════════════════════════
          // BODY
          // ═══════════════════════════════════════
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ─── Tags: format, genre, age_rating ───
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      PopTag(
                        label: isModern
                            ? s.tr('AU MODERN • PHONE SIM', 'AU MODERN • SIMULASI HP')
                            : s.tr('AU CLASSIC • CHAT & THREAD', 'AU CLASSIC • CHAT & THREAD'),
                        icon: isModern ? Icons.smartphone_rounded : Icons.forum_outlined,
                        backgroundColor: isModern ? tokens.accent : tokens.surfaceAlt,
                        textColor: isModern ? AppTheme.onColor(tokens.accent) : tokens.textPrimary,
                        fontSize: 10,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      ),
                      if (genre.isNotEmpty)
                        ...genre
                            .split(',')
                            .map(
                              (g) => PopTag(
                                label: g.trim().toUpperCase(),
                                backgroundColor: tokens.surfaceAlt,
                                textColor: tokens.textPrimary,
                                fontSize: 10,
                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                              ),
                            ),
                      if (ageRating.isNotEmpty)
                        PopTag(
                          label: ageRating.toUpperCase(),
                          backgroundColor: tokens.accentSecondary,
                          textColor: tokens.textPrimary,
                          fontSize: 10,
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        ),
                      if ((_series!['source_url'] ?? '').toString().trim().isNotEmpty)
                        Builder(
                          builder: (_) {
                            final rawSrc = (_series!['source_url'] ?? '').toString().trim();
                            final srcInfo = _getSourceInfo(rawSrc, s);
                            return GestureDetector(
                              key: const Key('series-source-url-badge'),
                              onTap: () => _launchSourceUrl(rawSrc),
                              child: PopTag(
                                label: srcInfo.badge,
                                icon: srcInfo.icon,
                                backgroundColor: srcInfo.color,
                                textColor: Colors.white,
                                fontSize: 10,
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // ─── Author Row: Avatar + Name + Follow ───
                  PopPanel(
                    borderRadius: tokens.cardRadius,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    shadowOffset: const Offset(3, 3),
                    child: Row(
                      children: [
                        GestureDetector(
                          onTap: () {
                            final authorId = author['id'];
                            if (authorId != null) {
                              Navigator.push(
                                context,
                                MaterialPageRoute(builder: (_) => AuthorProfileScreen(authorId: authorId)),
                              );
                            }
                          },
                          child: Container(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: tokens.border, width: tokens.borderWidth),
                            ),
                            child: CircleAvatar(
                              radius: 20,
                              backgroundColor: tokens.surfaceAlt,
                              backgroundImage: authorAvatar != null ? CachedNetworkImageProvider(authorAvatar) : null,
                              child: authorAvatar == null
                                  ? Icon(Icons.person_rounded, size: 20, color: tokens.textSecondary)
                                  : null,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                authorName,
                                style: TextStyle(
                                  fontFamily: tokens.displayFamily,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14.5,
                                  color: tokens.textPrimary,
                                ),
                              ),
                              Text(
                                s.tr('$followersCount followers', '$followersCount pengikut'),
                                style: TextStyle(
                                  fontFamily: AppTheme.bodyFontFamily,
                                  fontSize: 11.5,
                                  color: tokens.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        // Follow Button (hanya untuk Reader, sembunyikan di seri sendiri atau mode Author)
                        if (!isOwnSeries && canFollowAsReader)
                          PopButton(
                            text: _isFollowing ? s.tr('Following', 'Mengikuti') : s.tr('Follow', 'Ikuti'),
                            icon: _isFollowing ? Icons.check_rounded : Icons.person_add_alt_1_rounded,
                            isFullWidth: false,
                            height: 34,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            fontSize: 11.5,
                            backgroundColor: _isFollowing ? tokens.surfaceAlt : tokens.accent,
                            foregroundColor: _isFollowing ? tokens.textPrimary : AppTheme.onColor(tokens.accent),
                            onPressed: _toggleFollow,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // ─── Stats Row: views • episodes • likes ───
                  PopPanel(
                    borderRadius: tokens.cardRadius,
                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                    shadowOffset: const Offset(3, 3),
                    color: tokens.surfaceAlt,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        _StatChip(
                          icon: Icons.visibility_rounded,
                          value: _formatCount(_series!['total_views'] ?? 0),
                          label: s.tr('Views', 'Tayangan'),
                          tokens: tokens,
                        ),
                        Container(width: tokens.borderWidth, height: 28, color: tokens.border),
                        _StatChip(
                          icon: Icons.layers_rounded,
                          value: '${episodes.length}',
                          label: s.tr('Episodes', 'Episode'),
                          tokens: tokens,
                        ),
                        Container(width: tokens.borderWidth, height: 28, color: tokens.border),
                        _StatChip(
                          icon: Icons.favorite_rounded,
                          value: _formatCount(_series!['total_likes'] ?? 0),
                          label: s.tr('Likes', 'Suka'),
                          tokens: tokens,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // ─── Action Buttons Row: Like • Support • Share ───
                  Row(
                    children: [
                      // Like Button. Sekali ditekan, ikon terisi dan tombol
                      // terkunci - like bersifat permanen dan tidak bisa
                      // dibatalkan, jadi pembaca selalu melihat status likenya.
                      Expanded(
                        child: _ActionButton(
                          icon: _isLiked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                          label: _isLiked
                              ? s.tr(
                                  '${_formatCount(_series!['total_likes'] ?? 0)} Liked',
                                  '${_formatCount(_series!['total_likes'] ?? 0)} Disukai',
                                )
                              : _formatCount(_series!['total_likes'] ?? 0),
                          color: _isLiked ? tokens.accent : tokens.textPrimary,
                          backgroundColor: _isLiked ? tokens.accent.withAlpha(20) : tokens.surface,
                          tokens: tokens,
                          onTap: _toggleLike,
                          enabled: !_isLiked,
                        ),
                      ),
                      // Support / Donate Button (hide if own series)
                      if (!isOwnSeries) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          child: _ActionButton(
                            icon: Icons.volunteer_activism_rounded,
                            label: s.tr('Support', 'Dukung'),
                            color: tokens.textPrimary,
                            backgroundColor: tokens.accentSecondary.withAlpha(150),
                            tokens: tokens,
                            onTap: _showSupportDialog,
                          ),
                        ),
                      ],
                      const SizedBox(width: 8),
                      // Share Button
                      Expanded(
                        child: _ActionButton(
                          icon: Icons.share_rounded,
                          label: s.share,
                          color: tokens.textPrimary,
                          backgroundColor: tokens.surface,
                          tokens: tokens,
                          onTap: _shareSeries,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // ─── Start / Continue Reading Hero CTA Button ───
                  if (episodes.isNotEmpty) ...[
                    Builder(
                      builder: (_) {
                        final rawLastRead = _series?['last_read_episode'];
                        final Map<String, dynamic>? lastReadSummary = rawLastRead is Map
                            ? Map<String, dynamic>.from(rawLastRead)
                            : null;
                        Map<String, dynamic>? lastReadEp;
                        if (lastReadSummary != null) {
                          final lrId = lastReadSummary['episode_id'];
                          for (final item in episodes) {
                            if (item['id'] == lrId) {
                              lastReadEp = Map<String, dynamic>.from(item);
                              break;
                            }
                          }
                          lastReadEp ??= {
                            'id': lrId,
                            'episode_number': lastReadSummary['episode_number'],
                            'title': lastReadSummary['title'],
                            'is_premium': false,
                            'is_unlocked': true,
                            'coin_price': 0,
                          };
                        } else {
                          for (final item in episodes) {
                            if (item['is_last_read'] == true) {
                              lastReadEp = Map<String, dynamic>.from(item);
                              break;
                            }
                          }
                        }
                        final targetEp = lastReadEp ?? episodes.first;
                        final targetEpNum = targetEp['episode_number'] ?? targetEp['id'] ?? 1;
                        final isResume = lastReadEp != null;
                        return PopButton(
                          text: isResume
                              ? s.tr('Continue Reading · Ep. $targetEpNum', 'Lanjut Baca · Ep. $targetEpNum')
                              : isModern
                              ? s.tr('Open Phone Sim · Episode $targetEpNum', 'Buka Simulasi HP · Episode $targetEpNum')
                              : s.tr('Start Reading · Episode $targetEpNum', 'Mulai Membaca · Episode $targetEpNum'),
                          icon: isResume
                              ? Icons.play_arrow_rounded
                              : isModern
                              ? Icons.smartphone_rounded
                              : Icons.auto_stories_rounded,
                          height: 48,
                          backgroundColor: tokens.accent,
                          onPressed: () {
                            final bool isPremium = targetEp['is_premium'] == true;
                            final bool isUnlocked = targetEp['is_unlocked'] == true;
                            final bool isLocked = isPremium && !isUnlocked && !isOwnSeries;
                            _onEpisodeTap(targetEp, isLocked, isOwnSeries, targetEp['coin_price'] ?? 0);
                          },
                        );
                      },
                    ),
                    const SizedBox(height: 16),
                  ],

                  if (isModern) ...[
                    PopPanel(
                      borderRadius: tokens.cardRadius,
                      padding: const EdgeInsets.all(12),
                      shadowOffset: const Offset(2, 2),
                      color: tokens.surfaceAlt,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.touch_app_rounded, color: tokens.accent, size: 20),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              s.tr(
                                'AU Modern Guide: Inside the episode, you hold a character\'s phone. Tap the lockscreen, crack the PIN code from story clues, and explore Messages, Instagram, and secret Notes.',
                                'Panduan AU Modern: Di dalam episode, kamu akan memegang ponsel milik karakter. Ketuk lockscreen, pecahkan kode PIN dari petunjuk cerita, dan jelajahi Messages, Instagram, serta Notes rahasia.',
                              ),
                              style: TextStyle(
                                fontFamily: AppTheme.bodyFontFamily,
                                fontSize: 12,
                                height: 1.4,
                                color: tokens.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // ─── Synopsis (expandable PopPanel) ───
                  PopPanel(
                    borderRadius: tokens.cardRadius,
                    padding: const EdgeInsets.all(14),
                    shadowOffset: const Offset(3, 3),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.description_outlined, size: 18, color: tokens.accent),
                            const SizedBox(width: 8),
                            Text(
                              s.tr('Synopsis', 'Sinopsis'),
                              style: TextStyle(
                                fontFamily: tokens.displayFamily,
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: tokens.textPrimary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        GestureDetector(
                          onTap: () => setState(() => _synopsisExpanded = !_synopsisExpanded),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                synopsis,
                                maxLines: _synopsisExpanded ? 100 : 3,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: AppTheme.bodyFontFamily,
                                  fontSize: 13.5,
                                  color: tokens.textSecondary,
                                  height: 1.5,
                                ),
                              ),
                              if (synopsis.length > 100)
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(
                                    _synopsisExpanded
                                        ? s.tr('Show less', 'Tutup sinopsis')
                                        : s.tr('Read more...', 'Baca selengkapnya...'),
                                    style: TextStyle(
                                      fontFamily: tokens.displayFamily,
                                      color: tokens.accent,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // ─── Source / Wattpad Link ───
                  if ((_series!['source_url'] ?? '').toString().trim().isNotEmpty)
                    _buildSourceLinkButton((_series!['source_url'] ?? '').toString().trim(), theme, tokens, s),

                  const SizedBox(height: 14),

                  // ─── Episodes / Masterlist Switcher ───
                  Row(
                    children: [
                      Expanded(
                        child: PopSectionTitle(
                          title: s.tr(
                            'Episodes (${_series!['episode_count'] ?? episodes.length})',
                            'Daftar Episode (${_series!['episode_count'] ?? episodes.length})',
                          ),
                          icon: Icons.format_list_bulleted_rounded,
                        ),
                      ),
                      ChoiceChip(
                        label: Text(s.tr('Episodes', 'Episode')),
                        selected: _episodeTabIndex == 0,
                        onSelected: (_) => setState(() => _episodeTabIndex = 0),
                      ),
                      const SizedBox(width: 6),
                      ChoiceChip(
                        label: const Text('Masterlist'),
                        selected: _episodeTabIndex == 1,
                        onSelected: (_) => setState(() => _episodeTabIndex = 1),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // ═══════════════════════════════════════
          // EPISODE LIST / MASTERLIST & CAST
          // ═══════════════════════════════════════
          _episodeTabIndex == 1
              ? SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if ((_masterlist?.cast ?? []).isNotEmpty) ...[
                          Text(
                            s.tr('CHARACTER CAST', 'CAST KARAKTER'),
                            style: TextStyle(
                              fontFamily: tokens.displayFamily,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: tokens.textSecondary,
                              letterSpacing: 0.6,
                            ),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            height: 86,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: _masterlist!.cast.length,
                              separatorBuilder: (_, _) => const SizedBox(width: 10),
                              itemBuilder: (_, idx) {
                                final c = _masterlist!.cast[idx];
                                final avatarUrl = c.avatarPath.isNotEmpty ? ApiService.getImageUrl(c.avatarPath) : '';
                                return SizedBox(
                                  width: 170,
                                  child: PopPanel(
                                    borderRadius: tokens.cardRadius,
                                    padding: const EdgeInsets.all(10),
                                    shadowOffset: const Offset(2, 2),
                                    color: tokens.surfaceAlt,
                                    child: Row(
                                      children: [
                                        CircleAvatar(
                                          radius: 20,
                                          backgroundColor: tokens.surface,
                                          backgroundImage: avatarUrl.isNotEmpty
                                              ? CachedNetworkImageProvider(avatarUrl)
                                              : null,
                                          child: avatarUrl.isEmpty
                                              ? Icon(Icons.person_rounded, size: 18, color: tokens.textSecondary)
                                              : null,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Column(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                c.name,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 12.5,
                                                  color: tokens.textPrimary,
                                                ),
                                              ),
                                              if (c.handle.isNotEmpty)
                                                Text(
                                                  c.handle.startsWith('@') ? c.handle : '@${c.handle}',
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: TextStyle(fontSize: 11, color: tokens.textSecondary),
                                                ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],
                        if ((_masterlist?.parts ?? []).isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 24),
                            child: Center(
                              child: Text(
                                s.tr(
                                  'Masterlist is not available for this series yet.',
                                  'Masterlist belum tersedia untuk seri ini.',
                                ),
                                style: TextStyle(color: tokens.textSecondary),
                              ),
                            ),
                          )
                        else
                          ..._masterlist!.parts.map((part) {
                            final thumbUrl = part.teaserImage.isNotEmpty
                                ? ApiService.getImageUrl(part.teaserImage)
                                : '';
                            final matched = _episodes.cast<Map<String, dynamic>?>().firstWhere(
                              (e) => e?['id'] == part.episodeId,
                              orElse: () => null,
                            );
                            final bool isPartLocked =
                                !isOwnSeries &&
                                (matched != null
                                    ? (matched['is_premium'] == true && matched['is_unlocked'] != true)
                                    : (part.coinPrice > 0 && part.unlocked != true));
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: PopPanel(
                                borderRadius: tokens.cardRadius,
                                shadowOffset: const Offset(2, 2),
                                color: tokens.surfaceAlt,
                                padding: const EdgeInsets.all(10),
                                onTap: () {
                                  if (isPartLocked) {
                                    _onEpisodeTap(
                                      matched ??
                                          {
                                            'id': part.episodeId,
                                            'title': part.title,
                                            'episode_number': part.episodeNumber,
                                            'coin_price': part.coinPrice,
                                            'is_premium': true,
                                            'is_unlocked': false,
                                          },
                                      true,
                                      isOwnSeries,
                                      part.coinPrice,
                                    );
                                    return;
                                  }
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          ReadingScreen(seriesId: widget.seriesId, episodeId: part.episodeId),
                                    ),
                                  );
                                },
                                child: Row(
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: Container(
                                        width: 52,
                                        height: 62,
                                        color: tokens.surface,
                                        child: thumbUrl.isNotEmpty
                                            ? CachedNetworkImage(imageUrl: thumbUrl, fit: BoxFit.cover)
                                            : Center(
                                                child: Text(
                                                  '#${part.episodeNumber.toStringAsFixed(part.episodeNumber % 1 == 0 ? 0 : 1)}',
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.w800,
                                                    color: tokens.textPrimary,
                                                  ),
                                                ),
                                              ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Part ${part.episodeNumber.toStringAsFixed(part.episodeNumber % 1 == 0 ? 0 : 1)} · ${part.slideCount} Slide',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: tokens.accent,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            part.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontFamily: tokens.displayFamily,
                                              fontWeight: FontWeight.w700,
                                              fontSize: 14,
                                              color: tokens.textPrimary,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            part.coinPrice > 0
                                                ? s.tr('${part.coinPrice} Coins', '${part.coinPrice} Koin')
                                                : s.tr('Free', 'Gratis'),
                                            style: TextStyle(fontSize: 11.5, color: tokens.textSecondary),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Icon(
                                      isPartLocked
                                          ? Icons.lock_outline_rounded
                                          : (part.coinPrice > 0
                                                ? Icons.lock_open_rounded
                                                : Icons.chevron_right_rounded),
                                      size: 20,
                                      color: isPartLocked ? tokens.accent : tokens.textSecondary,
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }),
                      ],
                    ),
                  ),
                )
              : episodes.isEmpty
              ? SliverToBoxAdapter(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(40),
                      child: Column(
                        children: [
                          Icon(Icons.inbox_outlined, size: 48, color: tokens.textSecondary),
                          const SizedBox(height: 12),
                          Text(
                            s.tr('No episodes yet', 'Belum ada episode'),
                            style: TextStyle(
                              fontFamily: AppTheme.bodyFontFamily,
                              color: tokens.textSecondary,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : SliverList(
                  delegate: SliverChildBuilderDelegate((context, index) {
                    final ep = episodes[index];
                    final bool isPremium = ep['is_premium'] == true;
                    final bool isUnlocked = ep['is_unlocked'] == true;
                    final bool isLocked = isPremium && !isUnlocked && !isOwnSeries;
                    final int coinPrice = ep['coin_price'] ?? 0;

                    return PopPanel(
                      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      borderRadius: tokens.cardRadius,
                      shadowOffset: const Offset(2, 2),
                      color: isLocked ? tokens.surfaceAlt : tokens.surface,
                      onTap: () => _onEpisodeTap(ep, isLocked, isOwnSeries, coinPrice),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      child: Row(
                        children: [
                          // Episode number badge
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: isLocked ? tokens.accentSecondary : tokens.surfaceAlt,
                              borderRadius: BorderRadius.circular(tokens.controlRadius),
                              border: Border.all(
                                color: ep['is_last_read'] == true ? tokens.accent : tokens.border,
                                width: tokens.borderWidth,
                              ),
                            ),
                            child: Center(
                              child: isLocked
                                  ? Icon(Icons.lock_rounded, size: 18, color: tokens.textPrimary)
                                  : Text(
                                      '${ep['episode_number'] ?? index + 1}',
                                      style: TextStyle(
                                        fontFamily: tokens.displayFamily,
                                        fontWeight: FontWeight.w800,
                                        color: ep['is_last_read'] == true ? tokens.accent : tokens.textPrimary,
                                        fontSize: 13,
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          // Title, Read Marker & Date
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  ep['title'] ?? 'Episode ${ep['episode_number']}',
                                  style: TextStyle(
                                    fontFamily: tokens.displayFamily,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                    color: (ep['is_read'] == true && ep['is_last_read'] != true)
                                        ? tokens.textSecondary
                                        : tokens.textPrimary,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    if (ep['is_last_read'] == true)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: tokens.accent,
                                          borderRadius: BorderRadius.circular(5),
                                        ),
                                        child: Text(
                                          s.tr('Last Read', 'Terakhir Dibaca'),
                                          style: TextStyle(
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w800,
                                            color: AppTheme.onColor(tokens.accent),
                                          ),
                                        ),
                                      )
                                    else if (ep['is_read'] == true)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: Colors.green.withValues(alpha: 0.14),
                                          borderRadius: BorderRadius.circular(5),
                                        ),
                                        child: Text(
                                          s.tr('Read', 'Sudah Dibaca'),
                                          style: TextStyle(
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w700,
                                            color: Colors.green.shade700,
                                          ),
                                        ),
                                      ),
                                    if (ep['created_at'] != null)
                                      Text(
                                        _formatDate(ep['created_at']),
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
                          // Coin price badge for locked episodes
                          if (isLocked) ...[
                            PopTag(
                              label: s.tr('$coinPrice COINS', '$coinPrice KOIN'),
                              icon: Icons.monetization_on_rounded,
                              backgroundColor: tokens.accentSecondary,
                              textColor: tokens.textPrimary,
                              fontSize: 9.5,
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                            ),
                            const SizedBox(width: 4),
                          ],
                          // Jumlah suka episode
                          if (!isLocked) ...[
                            Icon(Icons.favorite_rounded, size: 14, color: tokens.textSecondary),
                            const SizedBox(width: 3),
                            Text(
                              _formatCount(ep['likes_count'] ?? 0),
                              style: TextStyle(
                                fontFamily: AppTheme.bodyFontFamily,
                                fontSize: 11,
                                color: tokens.textSecondary,
                              ),
                            ),
                            const SizedBox(width: 10),
                          ],
                          // Comment icon + jumlah komentar
                          if (!isLocked)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: Icon(Icons.mode_comment_outlined, size: 18, color: tokens.textSecondary),
                                  onPressed: () async {
                                    await CommentDrawer.show(context, ep['id']);
                                    if (!mounted) return;
                                    setState(() {
                                      _episodes.clear();
                                      _episodePage = 1;
                                      _hasMoreEpisodes = true;
                                    });
                                    await _loadEpisodes();
                                  },
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(),
                                  tooltip: s.tr('Comments', 'Komentar'),
                                ),
                                if ((ep['comments_count'] ?? 0) > 0) ...[
                                  const SizedBox(width: 2),
                                  Text(
                                    _formatCount(ep['comments_count'] ?? 0),
                                    style: TextStyle(
                                      fontFamily: AppTheme.bodyFontFamily,
                                      fontSize: 11,
                                      color: tokens.textSecondary,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          const SizedBox(width: 4),
                          // Lock or chevron
                          if (isPremium && isOwnSeries)
                            Icon(Icons.lock_open_rounded, size: 18, color: tokens.accent)
                          else if (isPremium && isUnlocked)
                            const Icon(Icons.check_circle_rounded, size: 18, color: Colors.green)
                          else if (!isPremium)
                            Icon(Icons.chevron_right_rounded, size: 20, color: tokens.textSecondary),
                        ],
                      ),
                    );
                  }, childCount: episodes.length),
                ),

          // ─── Load More / Loading Indicator ───
          if (_hasMoreEpisodes || _isLoadingEpisodes)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Center(
                  child: _isLoadingEpisodes
                      ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
                      : PopButton(
                          text: s.tr('Load more episodes', 'Muat episode lainnya'),
                          icon: Icons.expand_more_rounded,
                          isFullWidth: false,
                          height: 40,
                          backgroundColor: tokens.surfaceAlt,
                          foregroundColor: tokens.textPrimary,
                          onPressed: _loadEpisodes,
                        ),
                ),
              ),
            ),

          const SliverPadding(padding: EdgeInsets.only(bottom: 30)),
        ],
      ),
    );
  }

  String _formatDate(String dateStr) {
    try {
      final date = DateTime.parse(dateStr);
      return AppStrings.current.formatDate(date);
    } catch (_) {
      return '';
    }
  }
}

// ─── Action Button Widget ───
class _ActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final Color backgroundColor;
  final AppThemeTokens tokens;
  final VoidCallback onTap;

  /// Bila false, tombol tidak menerima ketukan. Dipakai tombol like yang
  /// terkunci setelah like pertama.
  final bool enabled;

  const _ActionButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.backgroundColor,
    required this.tokens,
    required this.onTap,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    return PopPanel(
      onTap: enabled ? onTap : null,
      borderRadius: tokens.cardRadius,
      color: backgroundColor,
      shadowOffset: const Offset(2, 2),
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontFamily: tokens.displayFamily,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Stat Chip Widget ───
class _StatChip extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  final AppThemeTokens tokens;

  const _StatChip({required this.icon, required this.value, required this.label, required this.tokens});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, size: 18, color: tokens.textSecondary),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontFamily: tokens.displayFamily,
            fontWeight: FontWeight.w800,
            fontSize: 15,
            color: tokens.textPrimary,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(fontFamily: AppTheme.bodyFontFamily, color: tokens.textSecondary, fontSize: 11),
        ),
      ],
    );
  }
}
