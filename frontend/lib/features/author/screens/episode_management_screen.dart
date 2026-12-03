import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/services/api_service.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/pop_panel.dart';
import '../../../core/utils/money_rules.dart';
import '../../../core/utils/user_message.dart';
import '../studio/classic_backup_restore_sheet.dart';
import '../studio/classic_export_helpers.dart';
import 'author_pro_screen.dart';
import 'classic_studio_screen.dart';
import 'modern_studio_screen.dart';
import 'page_editor_screen.dart';
import 'modern_external_episode_screen.dart';
import '../widgets/ai_story_partner_sheet.dart';

class EpisodeManagementScreen extends StatefulWidget {
  final int seriesId;
  final String seriesTitle;
  final bool autoCreateNextEpisode;

  const EpisodeManagementScreen({
    super.key,
    required this.seriesId,
    required this.seriesTitle,
    this.autoCreateNextEpisode = false,
  });

  @override
  State<EpisodeManagementScreen> createState() =>
      _EpisodeManagementScreenState();
}

class _EpisodeManagementScreenState extends State<EpisodeManagementScreen> {
  final List<_EpisodeDraft> _episodes = [];
  bool _isLoading = true;
  String? _errorMessage;
  String _auType = 'classic';
  dynamic _phoneConfig;
  dynamic _characters;
  bool _didTriggerAutoCreate = false;

  @override
  void initState() {
    super.initState();
    _seedFromCache();
    _fetchSeriesMetaAndEpisodes();
  }

  List<dynamic> _extractEpisodeItems(dynamic payload) {
    if (payload is List) return payload;
    if (payload is Map && payload['data'] is List) {
      return payload['data'] as List;
    }
    return const [];
  }

  bool _metadataReady = false;
  String _seriesStatus = 'draft';
  String _sourceUrl = '';
  String _seriesSynopsis = '';
  String _seriesSlug = '';

  void _applySeriesMeta(dynamic payload) {
    final items = payload is Map ? [payload] : payload;
    if (items is! List) return;
    for (final item in items) {
      if (item is Map && item['id'] == widget.seriesId) {
        _auType = (item['au_type'] ?? 'classic').toString().toLowerCase();
        _phoneConfig = item['phone_config'];
        _characters = item['characters'];
        _seriesStatus = (item['status'] ?? 'draft').toString();
        _sourceUrl = (item['source_url'] ?? '').toString().trim();
        _seriesSynopsis =
            (item['synopsis'] ?? item['description'] ?? '').toString().trim();
        _seriesSlug = (item['slug'] ?? '').toString().trim();
        _metadataReady = true;
        break;
      }
    }
  }

  String _shareUrlForEpisode(_EpisodeDraft episode) {
    return ApiConstants.episodeShareUrl(
      _seriesSlug.isNotEmpty ? _seriesSlug : widget.seriesId,
      episode.episodeNumber,
      fallbackSeriesId: widget.seriesId,
      fallbackEpisodeId: episode.id,
    );
  }

  Future<void> _quickBackupEpisodeJson(_EpisodeDraft episode) async {
    final epId = episode.id;
    if (epId == null) return;
    final s = context.strings;
    final feedback = await ClassicBackupRestoreSheet.quickExportAndShare(
      context,
      episodeId: epId,
    );
    if (!mounted) return;
    if (feedback != null && feedback.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(feedback)),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.tr(
              'Episode JSON backup ready to save or share.',
              'Cadangan JSON episode siap disimpan atau dibagikan.',
            ),
          ),
          backgroundColor: const Color(0xFF10B981),
        ),
      );
    }
  }

  Future<void> _copyEpisodePromo(_EpisodeDraft episode) async {
    final s = context.strings;
    final copy = buildEpisodePromoCopy(
      seriesTitle: widget.seriesTitle,
      episodeNumber: episode.episodeNumber,
      episodeTitle: episode.title,
      synopsis: _seriesSynopsis,
      url: _shareUrlForEpisode(episode),
      isIndonesian: s.code == 'id',
    );
    await Clipboard.setData(ClipboardData(text: copy));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          s.tr(
            'Title, synopsis, and link copied to clipboard.',
            'Judul, sinopsis, dan tautan episode disalin.',
          ),
        ),
        backgroundColor: const Color(0xFF10B981),
      ),
    );
  }

  void _applyEpisodesPayload(dynamic payload) {
    final data = _extractEpisodeItems(payload);
    _episodes.clear();
    for (final item in data) {
      if (item is! Map) continue;
      _episodes.add(
        _EpisodeDraft(
          id: (item['id'] as num?)?.toInt() ?? 0,
          title: (item['title'] ?? AppStrings.current.tr('Untitled', 'Tanpa Judul')).toString(),
          episodeNumber: (item['episode_number'] as num?) ?? 1,
          status: (item['status'] ?? 'draft').toString(),
          pagesCount: (item['pages_count'] as num?)?.toInt() ?? 0,
          coverUrl: item['cover_url']?.toString(),
          publishedAt: item['published_at']?.toString(),
          isPremium: item['is_premium'] == true,
          coinPrice: (item['coin_price'] as num?)?.toInt() ?? 0,
          auScript: item['au_script']?.toString(),
          modernSourceType: '${item['modern_source_type'] ?? 'studio'}',
          externalUrl: '${item['external_url'] ?? ''}',
          externalReviewStatus:
              '${item['external_review_status'] ?? 'pending_review'}',
        ),
      );
    }
  }

  void _seedFromCache() {
    final cachedSeries = ApiService.getCached(
      ApiEndpoints.authorSeriesUpdate(widget.seriesId),
    );
    if (cachedSeries != null && cachedSeries.success) {
      _applySeriesMeta(cachedSeries.payload);
    }
    final cachedEps = ApiService.getCached(
      ApiEndpoints.authorEpisodes(widget.seriesId),
    );
    if (cachedEps != null && cachedEps.success) {
      _applyEpisodesPayload(cachedEps.payload);
      _isLoading = false;
    }
  }

  Future<void> _fetchSeriesMetaAndEpisodes() async {
    MoneyRules.refresh();
    await Future.wait([
      ApiService.get(
        ApiEndpoints.authorSeriesUpdate(widget.seriesId),
        forceRefresh: true,
      ).then((sRes) {
        if (sRes.success && mounted) {
          setState(() => _applySeriesMeta(sRes.payload));
        }
      }),
      _fetchEpisodes(),
    ]);
    if (!mounted) return;
    if (!_metadataReady) {
      setState(() {
        _errorMessage = AppStrings.current.tr(
          'Failed to load series data. Please try again before opening the editor.',
          'Gagal memuat data seri. Coba lagi sebelum membuka editor.',
        );
        _isLoading = false;
      });
      return;
    }
    if (widget.autoCreateNextEpisode &&
        !_didTriggerAutoCreate &&
        mounted &&
        _metadataReady &&
        _errorMessage == null) {
      _didTriggerAutoCreate = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final existingDraft = _episodes
            .where((e) => e.status == 'draft')
            .lastOrNull;
        if (existingDraft != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                AppStrings.current.tr(
                  'Continuing draft: ${existingDraft.title}',
                  'Melanjutkan draft: ${existingDraft.title}',
                ),
              ),
              duration: const Duration(seconds: 2),
            ),
          );
          _openPageEditor(existingDraft);
        } else {
          _addEpisode();
        }
      });
    }
  }

  Future<void> _fetchEpisodes() async {
    try {
      final response = await ApiService.get(
        ApiEndpoints.authorEpisodes(widget.seriesId),
        forceRefresh: true,
      );
      if (!mounted) return;
      if (response.success) {
        final items = [..._extractEpisodeItems(response.payload)];
        final envelope = response.data;
        final meta = envelope is Map ? envelope['meta'] : null;
        final lastPage = meta is Map
            ? (meta['last_page'] as num?)?.toInt() ?? 1
            : 1;
        for (var page = 2; page <= lastPage; page++) {
          final next = await ApiService.get(
            ApiEndpoints.authorEpisodes(widget.seriesId),
            queryParams: {'page': page},
            forceRefresh: true,
          );
          if (!mounted) return;
          if (!next.success) throw Exception(userMessage(next));
          items.addAll(_extractEpisodeItems(next.payload));
        }
        setState(() {
          _applyEpisodesPayload(items);
          _errorMessage = null;
          _isLoading = false;
        });
      } else if (_episodes.isEmpty) {
        setState(() {
          _errorMessage = AppStrings.current.tr(
            'Failed to load episodes (${response.statusCode})',
            'Gagal mengambil data episode (${response.statusCode})',
          );
          _isLoading = false;
        });
      } else {
        setState(() => _isLoading = false);
      }
    } catch (e) {
      if (!mounted) return;
      if (_episodes.isEmpty) {
        setState(() {
          _errorMessage = AppStrings.current.networkOfflineMessage;
          _isLoading = false;
        });
      } else {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final s = context.strings;

    return Scaffold(
      backgroundColor: tokens.background,
      appBar: AppBar(
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: tokens.textPrimary),
          onPressed: () => Navigator.pop(context),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              s.episodeManagementTitle,
              style: TextStyle(
                fontFamily: tokens.displayFamily,
                fontWeight: FontWeight.w700,
                fontSize: 18,
                color: tokens.textPrimary,
              ),
            ),
            Text(
              widget.seriesTitle,
              style: TextStyle(
                fontSize: 12,
                color: tokens.textSecondary,
                fontWeight: FontWeight.normal,
              ),
            ),
          ],
        ),
        backgroundColor: tokens.background,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        actions: [
          IconButton(
            tooltip: s.tr('Series memory', 'Ingatan seri'),
            onPressed: () => AiStoryPartnerSheet.show(
              context,
              seriesId: widget.seriesId,
              initialTab: 2,
            ),
            icon: const Icon(Icons.psychology_outlined),
          ),
          IconButton(
            icon: Icon(
              Icons.auto_stories_rounded,
              color: _sourceUrl.isNotEmpty
                  ? const Color(0xFFFF6122)
                  : tokens.textSecondary,
            ),
            onPressed: _editSourceUrlDialog,
            tooltip: s.tr(
              'Set Wattpad / Reference Link',
              'Atur Link Wattpad / Referensi',
            ),
          ),
          IconButton(
            icon: Icon(Icons.add_box_rounded, color: tokens.accent),
            onPressed: () => _addEpisode(),
            tooltip: s.tr('Add Episode', 'Tambah Episode'),
          ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: tokens.accent))
          : _errorMessage != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: PopPanel(
                  padding: const EdgeInsets.all(24),
                  borderRadius: tokens.cardRadius,
                  shadowOffset: const Offset(3, 3),
                  backgroundColor: tokens.surface,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.error_outline_rounded,
                        size: 44,
                        color: Colors.red[400],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _errorMessage!,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: tokens.textPrimary),
                      ),
                      const SizedBox(height: 16),
                      PopButton(
                        label: s.retry,
                        isPrimary: true,
                        onPressed: () {
                          setState(() {
                            _isLoading = true;
                            _errorMessage = null;
                          });
                          _fetchSeriesMetaAndEpisodes();
                        },
                      ),
                    ],
                  ),
                ),
              ),
            )
          : _episodes.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: PopPanel(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 32,
                  ),
                  borderRadius: tokens.cardRadius,
                  shadowOffset: const Offset(3, 3),
                  backgroundColor: tokens.surface,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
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
                          Icons.auto_stories,
                          size: 34,
                          color: tokens.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        s.tr('No Episodes Yet', 'Belum Ada Episode'),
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
                          'Create your first episode and upload story pages now!',
                          'Buat episode pertamamu dan upload halaman cerita sekarang!',
                        ),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: tokens.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 20),
                      PopButton(
                        label: s.tr('Create First Episode', 'Buat Episode Pertama'),
                        icon: Icons.add_rounded,
                        isPrimary: true,
                        onPressed: () => _addEpisode(),
                      ),
                    ],
                  ),
                ),
              ),
            )
          : RefreshIndicator(
              color: tokens.accent,
              onRefresh: _fetchSeriesMetaAndEpisodes,
              child: ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: _episodes.length,
                itemBuilder: (context, i) {
                  final episode = _episodes[i];
                  return _EpisodeTile(
                    episode: episode,
                    tokens: tokens,
                    onTap: () => _openPreview(episode),
                    onEdit: () => _openPageEditor(episode),
                    onCopyPromo: () => _copyEpisodePromo(episode),
                    onBackupJson: _auType == 'classic'
                        ? () => _quickBackupEpisodeJson(episode)
                        : null,
                    onSettings: () => _openSettings(episode),
                    onAi: () => AiStoryPartnerSheet.show(
                      context,
                      seriesId: widget.seriesId,
                      episodeId: episode.id,
                      onDraftChanged: (_) async {
                        await _fetchSeriesMetaAndEpisodes();
                        return mounted;
                      },
                    ),
                    onPublish:
                        episode.status == 'draft' &&
                            (episode.pagesCount > 0 ||
                                (episode.modernSourceType == 'external_link' &&
                                    episode.externalReviewStatus ==
                                        'approved') ||
                                (episode.auScript != null &&
                                    episode.auScript!.isNotEmpty))
                        ? () => _publishEpisode(episode)
                        : null,
                    onDelete: () => _deleteEpisode(episode, i),
                  );
                },
              ),
            ),
    );
  }

  Future<void> _editSourceUrlDialog() async {
    final ctrl = TextEditingController(text: _sourceUrl);
    final tokens = AppTheme.tokensOf(context);
    final s = context.strings;
    final nextUrl = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: tokens.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: tokens.border, width: tokens.borderWidth),
        ),
        title: Row(
          children: [
            const Icon(
              Icons.auto_stories_rounded,
              color: Color(0xFFFF6122),
              size: 20,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                s.tr('Wattpad / Reference Link', 'Link Wattpad / Referensi'),
                style: TextStyle(
                  fontFamily: tokens.displayFamily,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: tokens.textPrimary,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              s.tr(
                'Paste the URL of your Wattpad story or reference work. Readers will see a special badge & button on the series page.',
                'Tempelkan URL cerita Wattpad atau referensi karyamu. Pembaca akan melihat penanda & tombol khusus di halaman series.',
              ),
              style: TextStyle(
                fontFamily: tokens.fontFamily,
                fontSize: 12,
                color: tokens.textSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              keyboardType: TextInputType.url,
              style: TextStyle(fontSize: 13, color: tokens.textPrimary),
              decoration: InputDecoration(
                hintText: 'https://www.wattpad.com/story/...',
                hintStyle: TextStyle(fontSize: 12, color: tokens.textSecondary),
                prefixIcon: const Icon(Icons.link_rounded, size: 18),
                filled: true,
                fillColor: tokens.surfaceAlt,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: tokens.border),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
              ),
            ),
          ],
        ),
        actions: [
          if (_sourceUrl.isNotEmpty)
            TextButton(
              onPressed: () => Navigator.pop(ctx, ''),
              child: Text(
                s.tr('Remove Link', 'Hapus Link'),
                style: const TextStyle(color: Colors.redAccent),
              ),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(s.cancel, style: TextStyle(color: tokens.textSecondary)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFF6122),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: Text(s.save),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (nextUrl == null || !mounted) return;

    final res = await ApiService.put(
      ApiEndpoints.authorSeriesUpdate(widget.seriesId),
      body: {'source_url': nextUrl},
    );
    if (!mounted) return;
    if (res.success) {
      setState(() {
        _sourceUrl = nextUrl.isEmpty
            ? ''
            : (nextUrl.startsWith('http://') || nextUrl.startsWith('https://')
                  ? nextUrl
                  : 'https://$nextUrl');
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            nextUrl.isEmpty
                ? s.tr(
                    'Wattpad / reference link removed.',
                    'Link Wattpad / referensi dihapus.',
                  )
                : s.tr(
                    'Wattpad / reference link saved.',
                    'Link Wattpad / referensi berhasil disimpan.',
                  ),
          ),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res.message.isNotEmpty
                ? res.message
                : s.tr(
                    'Failed to save reference link.',
                    'Gagal menyimpan link referensi.',
                  ),
          ),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _addEpisode() async {
    final s = context.strings;
    if (_auType == 'modern' &&
        !MoneyRules.current.isAuthorPro &&
        _episodes.length >= 3) {
      await AuthorProPaywall.showGate(
        context,
        featureTitle: s.tr(
          'AU Modern Episode Quota Full (3/3)',
          'Kuota Episode AU Modern Penuh (3/3)',
        ),
        description: s.tr(
          'Free Author accounts are limited to 3 episodes for Interactive AU Modern series. Upgrade to Author Pro to create unlimited AU Modern episodes.',
          'Akun Free Author dibatasi maksimal 3 episode untuk seri AU Modern Interaktif. Upgrade ke Author Pro untuk membuat episode AU Modern tanpa batas.',
        ),
      );
      return;
    }
    final modernMode = _auType == 'modern' ? await _pickModernMode() : null;
    if (_auType == 'modern' && (modernMode == null || !mounted)) return;
    if (modernMode == 'external_link') {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              ModernExternalEpisodeScreen(seriesId: widget.seriesId),
        ),
      );
      if (mounted) _fetchSeriesMetaAndEpisodes();
      return;
    }
    final titleCtrl = TextEditingController();
    final tokens = AppTheme.tokensOf(context);

    final title = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          MediaQuery.of(ctx).viewInsets.bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PopSectionTitle(
              title: s.tr('New Episode', 'Episode Baru'),
              subtitle: s.tr(
                'Give your new episode a title',
                'Beri judul untuk episode terbarumu',
              ),
            ),
            const SizedBox(height: 14),
            PopPanel(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
              borderRadius: tokens.inputRadius,
              shadowOffset: const Offset(2, 2),
              backgroundColor: tokens.surface,
              child: TextField(
                controller: titleCtrl,
                style: TextStyle(
                  fontFamily: tokens.fontFamily,
                  fontSize: 14,
                  color: tokens.textPrimary,
                ),
                decoration: InputDecoration(
                  hintText: s.tr(
                    'e.g. Episode 1: The Beginning',
                    'mis. Episode 1: Awal Mula Petualangan',
                  ),
                  hintStyle: TextStyle(
                    fontFamily: tokens.fontFamily,
                    color: tokens.textSecondary,
                    fontSize: 13,
                  ),
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
            const SizedBox(height: 20),
            PopButton(
              label: s.tr('Add Episode', 'Tambah Episode'),
              icon: Icons.add_circle_outline_rounded,
              isPrimary: true,
              onPressed: () {
                Navigator.pop(ctx, titleCtrl.text.trim());
              },
            ),
          ],
        ),
      ),
    );

    if (!mounted || title == null || title.isEmpty) return;

    setState(() => _isLoading = true);
    try {
      final response = await ApiService.post(
        ApiEndpoints.authorEpisodes(widget.seriesId),
        body: {
          'title': title,
          if (_auType == 'modern') 'modern_source_type': 'studio',
        },
      );
      if (response.success) {
        final payload = response.payload;
        if (payload is! Map || payload['id'] is! num) {
          throw FormatException(
            s.tr(
              'Invalid episode response. Reload the episode list.',
              'Respons episode tidak valid. Muat ulang daftar episode.',
            ),
          );
        }
        final newEp = _EpisodeDraft(
          id: (payload['id'] as num).toInt(),
          title: (payload['title'] ?? title).toString(),
          episodeNumber: (payload['episode_number'] as num?) ?? 1,
          status: (payload['status'] ?? 'draft').toString(),
          auScript: payload['au_script']?.toString(),
        );
        await _fetchEpisodes();
        if (mounted) _openPageEditor(newEp, preferredMode: modernMode);
      } else {
        if (mounted) setState(() => _isLoading = false);
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(userMessage(response))));
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      final message = e is FormatException
          ? e.message
          : s.tr(
              'Failed to create episode. Check your connection.',
              'Gagal membuat episode. Periksa koneksi Anda.',
            );
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  void _openPreview(_EpisodeDraft episode) async {
    final s = context.strings;
    if (_auType == 'modern' ||
        (episode.auScript != null &&
            episode.auScript!.trim().isNotEmpty &&
            episode.pagesCount == 0)) {
      _openPageEditor(episode);
      return;
    }
    if (episode.id == null || episode.pagesCount == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.tr(
              'No pages to preview yet',
              'Belum ada halaman untuk di-preview',
            ),
          ),
        ),
      );
      return;
    }
    setState(() => _isLoading = true);
    try {
      final response = await ApiService.get(
        ApiEndpoints.authorPages(episode.id!),
      );
      if (mounted) setState(() => _isLoading = false);

      if (response.success) {
        final List<dynamic> data = response.payload as List? ?? [];
        final pages = data
            .map((p) => ApiService.getImageUrl(p['image_path']))
            .toList();
        if (mounted) {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => PreviewScreen(title: episode.title, pages: pages),
            ),
          );
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                s.tr(
                  'Failed to load preview pages',
                  'Gagal memuat halaman preview',
                ),
              ),
            ),
          );
        }
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<String?> _pickModernMode() {
    final s = context.strings;
    return showModalBottomSheet<String>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.tr('How to create AU Modern', 'Cara membuat AU Modern'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              ListTile(
                leading: const Icon(Icons.phone_iphone),
                title: Text(
                  s.tr('Build in Modern Studio', 'Bangun di Modern Studio'),
                ),
                subtitle: Text(
                  s.tr(
                    'Create characters, phone apps, and storylines inside AltVerse.',
                    'Buat karakter, aplikasi ponsel, dan alur cerita di AltVerse.',
                  ),
                ),
                onTap: () => Navigator.pop(sheet, 'studio'),
              ),
              ListTile(
                leading: const Icon(Icons.link),
                title: Text(
                  s.tr('Paste AU Modern Link', 'Tempel tautan AU Modern'),
                ),
                subtitle: Text(
                  s.tr(
                    'Display your public story with AltVerse episode interactions.',
                    'Tampilkan cerita publik milikmu dengan interaksi episode AltVerse.',
                  ),
                ),
                onTap: () => Navigator.pop(sheet, 'external_link'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openPageEditor(_EpisodeDraft episode, {String? preferredMode}) async {
    final s = context.strings;
    if (episode.id == null || !mounted) return;
    if (!_metadataReady) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.tr(
              'Series data is not ready. Reload before opening the editor.',
              'Data seri belum siap. Muat ulang sebelum membuka editor.',
            ),
          ),
        ),
      );
      return;
    }
    if (_auType == 'modern') {
      final mode = preferredMode ?? await _pickModernMode();
      if (!mounted || mode == null) return;
      if (mode == 'external_link') {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ModernExternalEpisodeScreen(
              seriesId: widget.seriesId,
              episodeId: episode.id,
              initialTitle: episode.title,
              initialUrl: episode.externalUrl,
              initialReviewStatus: episode.externalReviewStatus,
              initialCoinPrice: episode.coinPrice,
            ),
          ),
        );
        if (mounted) _fetchSeriesMetaAndEpisodes();
        return;
      }
      if (episode.modernSourceType == 'external_link') {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
            title: Text(
              s.tr('Switch to Modern Studio?', 'Beralih ke Modern Studio?'),
            ),
            content: Text(
              s.tr(
                'This episode will use the story from AltVerse Studio. The external link will no longer be shown to readers.',
                'Episode ini akan memakai cerita dari Studio Altverse. Tautan eksternal tidak lagi menjadi sumber pembaca.',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: Text(s.cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: Text(s.tr('Switch to Studio', 'Beralih ke Studio')),
              ),
            ],
          ),
        );
        if (confirmed != true || !mounted) return;
        final result = await ApiService.patch(
          ApiEndpoints.authorEpisodeUpdate(episode.id!),
          body: {'modern_source_type': 'studio'},
        );
        if (!mounted) return;
        if (!result.success) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(userMessage(result))));
          return;
        }
      }
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ModernStudioScreen(
            seriesId: widget.seriesId,
            episodeId: episode.id!,
            episodeTitle: episode.title,
            initialPhoneConfig: _phoneConfig,
            initialCharacters: _characters,
            initialAuScript: episode.auScript,
            isAuthorPro: MoneyRules.current.isAuthorPro,
          ),
        ),
      );
      _fetchSeriesMetaAndEpisodes();
      return;
    }

    final tokens = AppTheme.tokensOf(context);
    final mode = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: tokens.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PopSectionTitle(
                title: s.tr(
                  'Choose AU Classic Editor Mode',
                  'Pilih Mode Editor AU Classic',
                ),
                subtitle: 'Episode: ${episode.title}',
              ),
              const SizedBox(height: 14),
              PopPanel(
                onTap: () => Navigator.pop(ctx, 'canvas'),
                padding: const EdgeInsets.all(14),
                borderRadius: tokens.cardRadius,
                shadowOffset: const Offset(2, 2),
                backgroundColor: tokens.surface,
                child: Row(
                  children: [
                    Icon(Icons.forum_outlined, color: tokens.accent, size: 24),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.tr(
                              'AU Classic Canvas (In-App Builder)',
                              'Kanvas AU Classic (In-App Builder)',
                            ),
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            s.tr(
                              'Compose WA chat bubbles, X tweets, novel narration & character bank',
                              'Susun bubble chat WA, tweet X, narasi novel & bank karakter',
                            ),
                            style: const TextStyle(fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              PopPanel(
                onTap: () => Navigator.pop(ctx, 'images'),
                padding: const EdgeInsets.all(14),
                borderRadius: tokens.cardRadius,
                shadowOffset: const Offset(2, 2),
                backgroundColor: tokens.surface,
                child: Row(
                  children: [
                    Icon(
                      Icons.collections_outlined,
                      color: tokens.textPrimary,
                      size: 24,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.tr(
                              'Quick Image Upload',
                              'Upload Gambar Cepat (Quick Upload)',
                            ),
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            s.tr(
                              'Upload ready-made chat screenshots or story pages',
                              'Unggah gambar screenshot chat atau halaman yang sudah jadi',
                            ),
                            style: const TextStyle(fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (!mounted || mode == null) return;
    if (mode == 'canvas') {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ClassicStudioScreen(
            seriesId: widget.seriesId,
            episodeId: episode.id!,
            episodeTitle: episode.title,
            seriesTitle: widget.seriesTitle,
            episodeNumber: episode.episodeNumber,
            seriesSynopsis: _seriesSynopsis,
            shareUrl: _shareUrlForEpisode(episode),
            initialAuScript: episode.auScript,
            initialCharacters: _characters,
          ),
        ),
      );
    } else {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PageEditorScreen(
            episodeId: episode.id!,
            episodeTitle: episode.title,
            seriesId: widget.seriesId,
            isClassicSeries: _auType == 'classic',
          ),
        ),
      );
    }
    _fetchSeriesMetaAndEpisodes();
  }

  void _openSettings(_EpisodeDraft episode) async {
    if (episode.id == null) return;
    final s = context.strings;

    bool isPremium = episode.isPremium;
    bool isScheduled = episode.status == 'scheduled';
    final priceCtrl = TextEditingController(
      text: episode.coinPrice > 0 ? episode.coinPrice.toString() : '5',
    );
    final titleCtrl = TextEditingController(text: episode.title);
    final tokens = AppTheme.tokensOf(context);

    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PopSectionTitle(
                title: s.tr('Episode Settings', 'Pengaturan Episode'),
                subtitle:
                    'Status: ${isScheduled
                        ? s.tr('Scheduled', 'Terjadwal')
                        : episode.status == 'published'
                        ? s.seriesFilterPublished
                        : s.tr('Draft', 'Draf')}',
              ),
              const SizedBox(height: 14),
              PopPanel(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 2,
                ),
                borderRadius: tokens.inputRadius,
                shadowOffset: const Offset(2, 2),
                backgroundColor: tokens.surface,
                child: TextField(
                  controller: titleCtrl,
                  decoration: InputDecoration(
                    labelText: s.tr('Episode Title', 'Judul Episode'),
                    border: InputBorder.none,
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              PopPanel(
                padding: EdgeInsets.zero,
                borderRadius: tokens.cardRadius,
                shadowOffset: const Offset(2, 2),
                backgroundColor: isPremium
                    ? Colors.amber.withValues(alpha: 0.15)
                    : tokens.surface,
                child: SwitchListTile(
                  title: Text(
                    s.tr('Premium Episode', 'Episode Premium'),
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  subtitle: Text(
                    s.tr(
                      'Readers must unlock this episode with coins to read it.',
                      'Pembaca harus membeli dengan koin untuk membaca episode ini.',
                    ),
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: isPremium,
                  activeTrackColor: tokens.accent,
                  onChanged: (val) => setModalState(() => isPremium = val),
                ),
              ),
              const SizedBox(height: 12),
              PopPanel(
                padding: EdgeInsets.zero,
                borderRadius: tokens.cardRadius,
                shadowOffset: const Offset(2, 2),
                backgroundColor: isScheduled
                    ? tokens.accent.withValues(alpha: 0.12)
                    : tokens.surface,
                child: SwitchListTile(
                  title: Text(
                    s.tr(
                      'Auto-Schedule Release [PRO]',
                      'Jadwalkan Rilis Otomatis [PRO]',
                    ),
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  subtitle: Text(
                    MoneyRules.current.isAuthorPro
                        ? s.tr(
                            'Mark this episode as Scheduled.',
                            'Tandai episode sebagai terjadwal (Scheduled).',
                          )
                        : s.tr(
                            'Author Pro subscribers only. Tap to unlock.',
                            'Khusus pelanggan Author Pro. Ketuk untuk membuka.',
                          ),
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: isScheduled,
                  activeTrackColor: tokens.accent,
                  onChanged: (val) {
                    if (!MoneyRules.current.isAuthorPro) {
                      Navigator.pop(ctx);
                      AuthorProPaywall.showGate(
                        context,
                        featureTitle: s.tr(
                          'Automatic Episode Release Scheduling',
                          'Penjadwalan Rilis Episode Otomatis',
                        ),
                        description: s.tr(
                          'Automatic episode release scheduling is exclusively available for Author Pro subscribers.',
                          'Fitur penjadwalan rilis episode otomatis hanya tersedia untuk pelanggan Author Pro.',
                        ),
                      );
                      return;
                    }
                    setModalState(() => isScheduled = val);
                  },
                ),
              ),
              if (isPremium) ...[
                const SizedBox(height: 14),
                PopPanel(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 2,
                  ),
                  borderRadius: tokens.inputRadius,
                  shadowOffset: const Offset(2, 2),
                  backgroundColor: tokens.surface,
                  child: TextField(
                    controller: priceCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: s.tr('Price (Coins)', 'Harga (Koin)'),
                      prefixIcon: const Icon(
                        Icons.monetization_on,
                        color: Colors.amber,
                        size: 20,
                      ),
                      border: InputBorder.none,
                      isDense: true,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              PopButton(
                label: s.tr('Save Settings', 'Simpan Pengaturan'),
                icon: Icons.save_rounded,
                isPrimary: true,
                onPressed: () async {
                  final newTitle = titleCtrl.text.trim();
                  final newPrice = int.tryParse(priceCtrl.text) ?? 5;

                  if (newTitle.isEmpty) return;

                  Navigator.pop(ctx, true);

                  setState(() => _isLoading = true);
                  try {
                    final response = await ApiService.patch(
                      ApiEndpoints.authorEpisodeUpdate(episode.id!),
                      body: {
                        'title': newTitle,
                        'is_premium': isPremium,
                        'coin_price': isPremium ? newPrice : 0,
                        if (MoneyRules.current.isAuthorPro)
                          'status': isScheduled
                              ? 'scheduled'
                              : episode.status == 'scheduled'
                              ? 'draft'
                              : episode.status,
                      },
                    );

                    if (response.success) {
                      _fetchEpisodes();
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              s.tr(
                                'Episode settings saved!',
                                'Pengaturan episode disimpan!',
                              ),
                            ),
                            backgroundColor: Colors.green,
                          ),
                        );
                      }
                    } else {
                      if (mounted) setState(() => _isLoading = false);
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(userMessage(response)),
                            backgroundColor: Colors.red,
                          ),
                        );
                      }
                    }
                  } catch (e) {
                    if (mounted) setState(() => _isLoading = false);
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _publishEpisode(_EpisodeDraft episode) async {
    if (episode.id == null) return;
    final s = AppStrings.current;
    setState(() => _isLoading = true);
    try {
      final response = await ApiService.post(
        ApiEndpoints.authorEpisodePublish(episode.id!),
        body: {},
      );
      if (response.success) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                _seriesStatus == 'draft'
                    ? s.tr(
                        'Episode published. Publish the series too so readers can see it.',
                        'Episode diterbitkan. Terbitkan juga serinya agar terlihat oleh pembaca.',
                      )
                    : s.tr(
                        'Episode published successfully.',
                        'Episode berhasil diterbitkan.',
                      ),
              ),
              backgroundColor: Colors.green,
            ),
          );
        }
        _fetchEpisodes();
      } else {
        setState(() => _isLoading = false);
        final body = response.data;
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                body['message'] ?? s.tr('Failed to publish', 'Gagal publish'),
              ),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _deleteEpisode(_EpisodeDraft episode, int index) async {
    final s = context.strings;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(s.tr('Delete Episode?', 'Hapus Episode?')),
        content: Text(
          s.tr(
            'Are you sure you want to delete "${episode.title}"? All pages will also be deleted.',
            'Apakah kamu yakin ingin menghapus "${episode.title}"? Semua halaman akan ikut terhapus.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.delete, style: const TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirmed != true || episode.id == null) return;

    setState(() => _isLoading = true);
    try {
      final response = await ApiService.delete(
        ApiEndpoints.authorEpisodeDelete(episode.id!),
      );
      if (response.success) {
        _fetchEpisodes();
      } else {
        if (mounted) setState(() => _isLoading = false);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                s.tr('Failed to delete episode', 'Gagal menghapus episode'),
              ),
            ),
          );
        }
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }
}

// ─── Data Model ───
class _EpisodeDraft {
  int? id;
  String title;
  num episodeNumber;
  String status;
  int pagesCount;
  String? coverUrl;
  String? publishedAt;
  bool isPremium;
  int coinPrice;
  String? auScript;
  String modernSourceType, externalUrl, externalReviewStatus;

  _EpisodeDraft({
    this.id,
    required this.title,
    this.episodeNumber = 1,
    this.status = 'draft',
    this.pagesCount = 0,
    this.coverUrl,
    this.publishedAt,
    this.isPremium = false,
    this.coinPrice = 0,
    this.auScript,
    this.modernSourceType = 'studio',
    this.externalUrl = '',
    this.externalReviewStatus = 'pending_review',
  });
}

// ─── Episode Tile Widget ───
class _EpisodeTile extends StatelessWidget {
  final _EpisodeDraft episode;
  final AppThemeTokens tokens;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onCopyPromo;
  final VoidCallback? onBackupJson;
  final VoidCallback onSettings;
  final VoidCallback onAi;
  final VoidCallback? onPublish;
  final VoidCallback onDelete;

  const _EpisodeTile({
    required this.episode,
    required this.tokens,
    required this.onTap,
    required this.onEdit,
    required this.onCopyPromo,
    this.onBackupJson,
    required this.onSettings,
    required this.onAi,
    required this.onPublish,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    Color statusColor;
    String statusText;
    switch (episode.status) {
      case 'published':
        statusColor = Colors.green[700]!;
        statusText = s.seriesFilterPublished;
        break;
      case 'scheduled':
        statusColor = Colors.orange[800]!;
        statusText = s.tr('Scheduled', 'Terjadwal');
        break;
      default:
        statusColor = Colors.grey[600]!;
        statusText = s.tr('Draft', 'Draf');
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: PopPanel(
        onTap: onTap,
        padding: const EdgeInsets.all(12),
        borderRadius: tokens.cardRadius,
        shadowOffset: const Offset(2.5, 2.5),
        borderWidth: tokens.borderWidth,
        backgroundColor: tokens.surface,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
            // Episode Number Badge
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: tokens.surfaceSecondary,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: tokens.border, width: 1.5),
              ),
              child: Center(
                child: Text(
                  'Ep.${episode.episodeNumber}',
                  style: TextStyle(
                    fontFamily: tokens.displayFamily,
                    fontWeight: FontWeight.w800,
                    fontSize: 11,
                    color: tokens.textPrimary,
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
                    episode.title,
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
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Text(
                        episode.modernSourceType == 'external_link'
                            ? '${s.tr('External link', 'Tautan eksternal')} | ${episode.externalReviewStatus == 'approved'
                                  ? s.tr('Approved', 'Disetujui')
                                  : episode.externalReviewStatus == 'rejected'
                                  ? s.tr('Needs revision', 'Perlu perbaikan')
                                  : s.tr('Pending review', 'Menunggu peninjauan')}'
                            : s.tr(
                                '${episode.pagesCount} pages',
                                '${episode.pagesCount} halaman',
                              ),
                        style: TextStyle(
                          fontSize: 11,
                          color: tokens.textSecondary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (episode.isPremium)
                        PopTag(
                          label: '${episode.coinPrice} ${s.tr('Coins', 'Koin')}',
                          isAccent: true,
                          fontSize: 9,
                        ),
                    ],
                  ),
                ],
              ),
            ),
            // Status badge
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: tokens.border, width: 1.2),
              ),
              child: Text(
                statusText,
                style: TextStyle(
                  fontSize: 10,
                  color: statusColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 4),
            // Edit Pages button
            IconButton(
              icon: Icon(Icons.edit_note, size: 20, color: tokens.accent),
              onPressed: onEdit,
              tooltip: s.tr('Edit Pages', 'Edit Halaman'),
            ),
            // Settings button
            PopupMenuButton<String>(
              tooltip: s.tr('Episode actions', 'Aksi episode'),
              icon: Icon(Icons.more_horiz, color: tokens.textSecondary),
              onSelected: (action) {
                if (action == 'ai') {
                  onAi();
                } else if (action == 'backup_json') {
                  onBackupJson?.call();
                } else {
                  onSettings();
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'ai',
                  child: Text(
                    s.tr(
                      'Episode discussion & memory',
                      'Diskusi dan ingatan episode',
                    ),
                  ),
                ),
                if (onBackupJson != null)
                  PopupMenuItem(
                    value: 'backup_json',
                    child: Text(
                      s.tr('Backup JSON', 'Cadangkan JSON'),
                    ),
                  ),
                PopupMenuItem(
                  value: 'settings',
                  child: Text(s.tr('Episode settings', 'Pengaturan episode')),
                ),
              ],
            ),
            // Publish button (only for drafts with pages)
            if (onPublish != null)
              IconButton(
                icon: Icon(
                  Icons.publish_rounded,
                  size: 20,
                  color: Colors.green[700],
                ),
                onPressed: onPublish,
                tooltip: s.tr('Publish', 'Terbitkan'),
              ),
            // Delete button
            IconButton(
              icon: Icon(
                Icons.delete_outline,
                size: 18,
                color: Colors.red[400],
              ),
                onPressed: onDelete,
              ),
            ],
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: tokens.accent,
                  backgroundColor: tokens.surfaceSecondary,
                  minimumSize: const Size(48, 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: BorderSide(
                      color: tokens.border.withValues(alpha: 0.6),
                    ),
                  ),
                ),
                onPressed: onCopyPromo,
                icon: const Icon(Icons.content_copy_rounded, size: 16),
                label: Text(
                  s.tr(
                    'Copy Title + Synopsis + Link',
                    'Salin Judul + Sinopsis + Tautan',
                  ),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
