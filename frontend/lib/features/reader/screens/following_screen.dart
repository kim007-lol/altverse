import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/auth_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/pop_panel.dart';
import 'author_profile_screen.dart';
import 'reader_profile_screen.dart';

/// Jejaring satu arah berbasis peran:
/// - Mode Reader (atau profil Reader publik): hanya daftar **Following** (Author).
/// - Mode Author (atau profil Author): hanya daftar **Followers** (Reader pengikutnya).
class FollowingScreen extends StatefulWidget {
  final int? userId;
  final bool showFollowers;
  final String? subjectName;

  const FollowingScreen({super.key, this.userId, this.showFollowers = false, this.subjectName});

  @override
  State<FollowingScreen> createState() => _FollowingScreenState();
}

class _FollowingScreenState extends State<FollowingScreen> {
  List<dynamic> _items = [];
  bool _isLoading = true;
  bool _hasError = false;
  String? _errorMessage;
  final Set<int> _togglingFollow = {};

  bool get _isViewingOther => widget.userId != null;

  bool _effectiveShowFollowers(AuthProvider auth) {
    if (widget.showFollowers) return true;
    if (!_isViewingOther && auth.role == 'author') return true;
    return false;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _fetchList();
    });
  }

  Future<void> _fetchList() async {
    if (!mounted) return;
    final auth = context.read<AuthProvider>();
    final showFollowers = _effectiveShowFollowers(auth);

    setState(() {
      _isLoading = true;
      _hasError = false;
      _errorMessage = null;
    });

    final String endpoint;
    if (showFollowers) {
      endpoint = _isViewingOther ? ApiEndpoints.userFollowers(widget.userId!) : ApiEndpoints.authorFollowers;
    } else {
      endpoint = _isViewingOther ? ApiEndpoints.userFollowing(widget.userId!) : ApiEndpoints.following;
    }

    try {
      final res = await ApiService.get(endpoint);
      if (!mounted) return;
      if (res.success) {
        final rawData = res.data;
        final List<dynamic> list = rawData is Map && rawData['data'] is List
            ? List<dynamic>.from(rawData['data'] as List)
            : (res.payload is List ? List<dynamic>.from(res.payload as List) : []);
        setState(() {
          _items = list;
          _isLoading = false;
        });
      } else {
        setState(() {
          _isLoading = false;
          _hasError = true;
          _errorMessage = res.message;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _hasError = true;
      });
    }
  }

  Future<void> _unfollowAuthor(int authorId) async {
    if (_togglingFollow.contains(authorId)) return;
    final auth = context.read<AuthProvider>();
    if (auth.role != 'reader') return;
    final s = AppStrings.current;

    setState(() => _togglingFollow.add(authorId));
    try {
      final res = await ApiService.post(ApiEndpoints.followToggle(authorId), body: {});
      if (!mounted) return;
      if (res.success) {
        final following = (res.payload is Map) ? res.payload['following'] : false;
        if (following != true) {
          setState(() => _items.removeWhere((a) => _entryId(a) == authorId));
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(s.tr('Unfollowed creator', 'Berhenti mengikuti kreator')),
              duration: const Duration(seconds: 1),
            ),
          );
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              res.message.isNotEmpty
                  ? res.message
                  : s.tr('Failed to update follow status', 'Gagal mengubah status ikuti'),
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(s.tr('Failed to update follow status', 'Gagal mengubah follow')),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _togglingFollow.remove(authorId));
    }
  }

  int _entryId(dynamic entry) {
    if (entry is! Map) return 0;
    final v = entry['id'] ?? entry['followed_id'] ?? entry['follower_id'];
    return v is int ? v : int.tryParse('${v ?? 0}') ?? 0;
  }

  Future<void> _confirmRemoveFollower(dynamic entry) async {
    final followerId = _entryId(entry);
    if (followerId <= 0 || _togglingFollow.contains(followerId)) return;
    final auth = context.read<AuthProvider>();
    if (auth.role != 'author') return;
    final s = AppStrings.current;

    final name = (entry['name'] ?? entry['username'] ?? s.tr('Reader', 'Pembaca')).toString();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final ds = ctx.strings;
        return AlertDialog(
          title: Text(ds.tr('Remove Follower?', 'Hapus Pengikut?')),
          content: Text(
            ds.tr(
              '$name will no longer follow your Creator account.',
              '$name tidak lagi menjadi pengikut akun Authormu.',
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ds.cancel)),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.red[600]),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(ds.tr('Remove', 'Hapus')),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;

    setState(() => _togglingFollow.add(followerId));
    try {
      final res = await ApiService.delete(ApiEndpoints.authorRemoveFollower(followerId));
      if (!mounted) return;
      if (res.success) {
        setState(() => _items.removeWhere((e) => _entryId(e) == followerId));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(s.tr('Follower removed', 'Pengikut berhasil dihapus')),
            duration: const Duration(seconds: 2),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              res.message.isNotEmpty
                  ? res.message
                  : s.tr('Failed to remove follower', 'Gagal menghapus pengikut'),
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(s.tr('Failed to remove follower', 'Gagal menghapus pengikut')),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _togglingFollow.remove(followerId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final auth = context.watch<AuthProvider>();
    final s = context.strings;
    final showFollowers = _effectiveShowFollowers(auth);
    final canMutateFollow = !showFollowers && !_isViewingOther && auth.role == 'reader';
    final canRemoveFollower = showFollowers && !_isViewingOther && auth.role == 'author';

    final String title;
    if (showFollowers) {
      title = widget.subjectName != null && widget.subjectName!.isNotEmpty
          ? '${s.followersTitle} • ${widget.subjectName}'
          : s.tr('Creator Followers', 'Followers Author');
    } else {
      title = widget.subjectName != null && widget.subjectName!.isNotEmpty
          ? s.tr('Following • ${widget.subjectName}', 'Diikuti ${widget.subjectName}')
          : s.tr('Followed Creators', 'Kreator Diikuti');
    }

    return Scaffold(
      backgroundColor: tokens.background,
      appBar: AppBar(
        backgroundColor: tokens.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: Text(
          title,
          style: TextStyle(
            fontFamily: tokens.displayFamily,
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: tokens.textPrimary,
          ),
        ),
        centerTitle: true,
      ),
      body: _buildBody(tokens, s, showFollowers, canMutateFollow, canRemoveFollower),
    );
  }

  Widget _buildBody(
    AppThemeTokens tokens,
    AppStrings s,
    bool showFollowers,
    bool canMutateFollow,
    bool canRemoveFollower,
  ) {
    if (_isLoading) {
      return Center(child: CircularProgressIndicator(color: tokens.accent));
    }

    if (_hasError) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: PopPanel(
            padding: const EdgeInsets.all(24),
            borderRadius: tokens.cardRadius,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.error_outline_rounded, size: 44, color: tokens.textSecondary),
                const SizedBox(height: 12),
                Text(
                  _errorMessage?.isNotEmpty == true
                      ? _errorMessage!
                      : s.tr('Failed to load list', 'Gagal memuat daftar'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: tokens.textPrimary, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 14),
                PopButton(
                  label: s.retry,
                  isFullWidth: false,
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  onPressed: _fetchList,
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (_items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: PopPanel(
            padding: const EdgeInsets.all(28),
            borderRadius: tokens.cardRadius,
            backgroundColor: tokens.surface,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  showFollowers ? Icons.people_outline_rounded : Icons.person_add_alt_1_outlined,
                  size: 52,
                  color: tokens.accent,
                ),
                const SizedBox(height: 14),
                Text(
                  showFollowers
                      ? s.tr('No followers yet', 'Belum ada pengikut')
                      : (_isViewingOther
                            ? s.tr('Not following any creators yet', 'Belum mengikuti kreator')
                            : s.tr('No followed creators yet', 'Belum ada kreator diikuti')),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: tokens.displayFamily,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: tokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  showFollowers
                      ? s.tr(
                          'Publish your best AU stories so readers follow your episode updates.',
                          'Publikasikan karya AU terbaikmu agar pembaca mengikuti pembaruan episodemu.',
                        )
                      : (_isViewingOther
                            ? s.tr(
                                'This reader is not following any creators yet.',
                                'Pembaca ini belum mengikuti author mana pun.',
                              )
                            : s.tr(
                                'Find your favorite creators from Explore or any series detail page!',
                                'Temukan author favoritmu dari Discover atau halaman detail series!',
                              )),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: tokens.textSecondary, height: 1.45),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return RefreshIndicator(
      color: tokens.accent,
      onRefresh: _fetchList,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        itemCount: _items.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, i) {
          final item = _items[i];
          return showFollowers
              ? _FollowerTile(
                  entry: item,
                  tokens: tokens,
                  canRemove: canRemoveFollower,
                  isBusy: _togglingFollow.contains(_entryId(item)),
                  onRemove: () => _confirmRemoveFollower(item),
                )
              : _FollowingAuthorTile(
                  entry: item,
                  tokens: tokens,
                  canUnfollow: canMutateFollow,
                  isBusy: _togglingFollow.contains(_entryId(item)),
                  onUnfollow: () => _unfollowAuthor(_entryId(item)),
                );
        },
      ),
    );
  }
}

class _FollowerTile extends StatelessWidget {
  final dynamic entry;
  final AppThemeTokens tokens;
  final bool canRemove;
  final bool isBusy;
  final VoidCallback? onRemove;

  const _FollowerTile({
    required this.entry,
    required this.tokens,
    this.canRemove = false,
    this.isBusy = false,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final userId = entry['id'] is int ? entry['id'] as int : int.tryParse('${entry['id'] ?? 0}') ?? 0;
    final name = (entry['name'] ?? entry['pen_name'] ?? s.tr('Reader', 'Pembaca')).toString();
    final handle = (entry['username'] ?? entry['name'] ?? '').toString();
    final imgUrl = entry['avatar_url'] != null ? ApiService.getImageUrl(entry['avatar_url']) : '';
    final level = entry['level'] ?? 1;

    return PopPanel(
      onTap: userId > 0
          ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => ReaderProfileScreen(userId: userId)))
          : null,
      padding: const EdgeInsets.all(14),
      borderRadius: tokens.cardRadius,
      shadowOffset: const Offset(2, 2),
      backgroundColor: tokens.surface,
      child: Row(
        children: [
          Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: tokens.border, width: tokens.borderWidth),
            ),
            child: CircleAvatar(
              radius: 23,
              backgroundColor: tokens.surfaceAlt,
              backgroundImage: imgUrl.isNotEmpty ? CachedNetworkImageProvider(imgUrl, maxWidth: 160) : null,
              child: imgUrl.isEmpty ? Icon(Icons.person_rounded, size: 22, color: tokens.textSecondary) : null,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: tokens.displayFamily,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: tokens.textPrimary,
                  ),
                ),
                if (handle.isNotEmpty)
                  Text(
                    '@$handle',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: tokens.textSecondary),
                  ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: tokens.surfaceAlt,
              borderRadius: BorderRadius.circular(tokens.controlRadius),
              border: Border.all(color: tokens.border, width: 1),
            ),
            child: Text(
              'Lv.$level',
              style: TextStyle(
                fontFamily: tokens.displayFamily,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: tokens.accent,
              ),
            ),
          ),
          if (canRemove && userId > 0) ...[
            const SizedBox(width: 8),
            PopButton(
              label: s.tr('Remove', 'Hapus'),
              isPrimary: false,
              isFullWidth: false,
              isLoading: isBusy,
              height: 32,
              fontSize: 11,
              foregroundColor: Colors.red[600],
              padding: const EdgeInsets.symmetric(horizontal: 10),
              onPressed: isBusy ? null : onRemove,
            ),
          ],
        ],
      ),
    );
  }
}

class _FollowingAuthorTile extends StatelessWidget {
  final dynamic entry;
  final AppThemeTokens tokens;
  final bool canUnfollow;
  final bool isBusy;
  final VoidCallback onUnfollow;

  const _FollowingAuthorTile({
    required this.entry,
    required this.tokens,
    required this.canUnfollow,
    required this.isBusy,
    required this.onUnfollow,
  });

  String _formatCount(int n) {
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K';
    return n.toString();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final authorId = entry['id'] is int ? entry['id'] as int : int.tryParse('${entry['id'] ?? 0}') ?? 0;
    final rawPen = (entry['pen_name'] as String?)?.trim();
    final name = (entry['name'] ?? '').toString();
    final penName = (rawPen != null && rawPen.isNotEmpty)
        ? rawPen
        : (name.isNotEmpty ? name : s.tr('Creator', 'Author'));
    final imgUrl = entry['avatar_url'] != null ? ApiService.getImageUrl(entry['avatar_url']) : '';
    final followersCount = (entry['followers_count'] as num?)?.toInt() ?? 0;
    final seriesCount = (entry['series_count'] as num?)?.toInt() ?? 0;

    return PopPanel(
      onTap: authorId > 0
          ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => AuthorProfileScreen(authorId: authorId)))
          : null,
      padding: const EdgeInsets.all(14),
      borderRadius: tokens.cardRadius,
      shadowOffset: const Offset(2, 2),
      backgroundColor: tokens.surface,
      child: Row(
        children: [
          Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: tokens.accent, width: tokens.borderWidth + 0.5),
            ),
            child: CircleAvatar(
              radius: 25,
              backgroundColor: tokens.surfaceAlt,
              backgroundImage: imgUrl.isNotEmpty ? CachedNetworkImageProvider(imgUrl, maxWidth: 160) : null,
              child: imgUrl.isEmpty ? Icon(Icons.person_rounded, size: 24, color: tokens.textSecondary) : null,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  penName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: tokens.displayFamily,
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: tokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(Icons.people_alt_outlined, size: 13, color: tokens.textSecondary),
                    const SizedBox(width: 4),
                    Text(
                      s.tr(
                        '${_formatCount(followersCount)} followers',
                        '${_formatCount(followersCount)} pengikut',
                      ),
                      style: TextStyle(fontSize: 11.5, color: tokens.textSecondary, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(width: 10),
                    Icon(Icons.auto_stories_outlined, size: 13, color: tokens.textSecondary),
                    const SizedBox(width: 4),
                    Text(
                      s.tr('$seriesCount series', '$seriesCount series'),
                      style: TextStyle(fontSize: 11.5, color: tokens.textSecondary, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (canUnfollow)
            PopButton(
              label: s.unfollowAction,
              isPrimary: false,
              isFullWidth: false,
              isLoading: isBusy,
              height: 34,
              fontSize: 11.5,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              onPressed: isBusy ? null : onUnfollow,
            )
          else
            Icon(Icons.chevron_right_rounded, color: tokens.textSecondary),
        ],
      ),
    );
  }
}
