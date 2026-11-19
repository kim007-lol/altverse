import 'package:flutter/material.dart';
import '../../../core/services/api_service.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/pop_panel.dart';
import '../../../core/utils/money_rules.dart';
import '../../../core/utils/user_message.dart';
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
        _metadataReady = true;
        break;
      }
    }
  }

  void _applyEpisodesPayload(dynamic payload) {
    final data = _extractEpisodeItems(payload);
    _episodes.clear();
    for (final item in data) {
      if (item is! Map) continue;
      _episodes.add(
        _EpisodeDraft(
          id: (item['id'] as num?)?.toInt() ?? 0,
          title: (item['title'] ?? 'Untitled').toString(),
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
        _errorMessage =
            'Gagal memuat data seri. Coba lagi sebelum membuka editor.';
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
              content: Text('Melanjutkan draft: ${existingDraft.title}'),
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
          _errorMessage =
              'Gagal mengambil data episode (${response.statusCode})';
          _isLoading = false;
        });
      } else {
        setState(() => _isLoading = false);
      }
    } catch (e) {
      if (!mounted) return;
      if (_episodes.isEmpty) {
        setState(() {
          _errorMessage = 'Gagal terhubung ke server. Periksa koneksi Anda.';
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
              'Manajemen Episode',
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
            tooltip: 'Ingatan seri',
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
            tooltip: 'Atur Link Wattpad / Referensi',
          ),
          IconButton(
            icon: Icon(Icons.add_box_rounded, color: tokens.accent),
            onPressed: () => _addEpisode(),
            tooltip: 'Tambah Episode',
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
                        label: 'Coba Lagi',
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
                        'Belum Ada Episode',
                        style: TextStyle(
                          fontFamily: tokens.displayFamily,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: tokens.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Buat episode pertamamu dan upload halaman cerita sekarang!',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: tokens.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 20),
                      PopButton(
                        label: 'Buat Episode Pertama',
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
                'Link Wattpad / Referensi',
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
              'Tempelkan URL cerita Wattpad atau referensi karyamu. Pembaca akan melihat penanda & tombol khusus di halaman series.',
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
              child: const Text(
                'Hapus Link',
                style: TextStyle(color: Colors.redAccent),
              ),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Batal', style: TextStyle(color: tokens.textSecondary)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFF6122),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Simpan'),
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
                ? 'Link Wattpad / referensi dihapus.'
                : 'Link Wattpad / referensi berhasil disimpan.',
          ),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res.message.isNotEmpty
                ? res.message
                : 'Gagal menyimpan link referensi.',
          ),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _addEpisode() async {
    if (_auType == 'modern' &&
        !MoneyRules.current.isAuthorPro &&
        _episodes.length >= 3) {
      await AuthorProPaywall.showGate(
        context,
        featureTitle: 'Kuota Episode AU Modern Penuh (3/3)',
        description:
            'Akun Free Author dibatasi maksimal 3 episode untuk seri AU Modern Interaktif. Upgrade ke Author Pro untuk membuat episode AU Modern tanpa batas.',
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
              title: 'New Episode',
              subtitle: 'Beri judul untuk episode terbarumu',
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
                  hintText: 'mis. Episode 1: Awal Mula Petualangan',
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
              label: 'Tambah Episode',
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
          throw const FormatException(
            'Respons episode tidak valid. Muat ulang daftar episode.',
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
          : 'Gagal membuat episode. Periksa koneksi Anda.';
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  void _openPreview(_EpisodeDraft episode) async {
    if (_auType == 'modern' ||
        (episode.auScript != null &&
            episode.auScript!.trim().isNotEmpty &&
            episode.pagesCount == 0)) {
      _openPageEditor(episode);
      return;
    }
    if (episode.id == null || episode.pagesCount == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Belum ada halaman untuk di-preview')),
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
            const SnackBar(content: Text('Gagal memuat halaman preview')),
          );
        }
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<String?> _pickModernMode() => showModalBottomSheet<String>(
    context: context,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Cara membuat AU Modern',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.phone_iphone),
              title: const Text('Bangun di Modern Studio'),
              subtitle: const Text(
                'Buat karakter, aplikasi ponsel, dan alur cerita di Altverse.',
              ),
              onTap: () => Navigator.pop(sheet, 'studio'),
            ),
            ListTile(
              leading: const Icon(Icons.link),
              title: const Text('Tempel tautan AU Modern'),
              subtitle: const Text(
                'Tampilkan cerita publik milikmu dengan interaksi episode Altverse.',
              ),
              onTap: () => Navigator.pop(sheet, 'external_link'),
            ),
          ],
        ),
      ),
    ),
  );

  void _openPageEditor(_EpisodeDraft episode, {String? preferredMode}) async {
    if (episode.id == null || !mounted) return;
    if (!_metadataReady) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Data seri belum siap. Muat ulang sebelum membuka editor.',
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
            title: const Text('Beralih ke Modern Studio?'),
            content: const Text(
              'Episode ini akan memakai cerita dari Studio Altverse. Tautan eksternal tidak lagi menjadi sumber pembaca.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: const Text('Batal'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: const Text('Beralih ke Studio'),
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
                title: 'Pilih Mode Editor AU Classic',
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
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Kanvas AU Classic (In-App Builder)',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Susun bubble chat WA, tweet X, narasi novel & bank karakter',
                            style: TextStyle(fontSize: 11.5),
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
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Upload Gambar Cepat (Quick Upload)',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Unggah gambar screenshot chat atau halaman yang sudah jadi',
                            style: TextStyle(fontSize: 11.5),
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
                title: 'Pengaturan Episode',
                subtitle:
                    'Status: ${isScheduled
                        ? 'Scheduled'
                        : episode.status == 'published'
                        ? 'Published'
                        : 'Draft'}',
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
                  decoration: const InputDecoration(
                    labelText: 'Judul Episode',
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
                    'Episode Premium',
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  subtitle: const Text(
                    'Pembaca harus membeli dengan koin untuk membaca episode ini.',
                    style: TextStyle(fontSize: 12),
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
                    'Jadwalkan Rilis Otomatis [PRO]',
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  subtitle: Text(
                    MoneyRules.current.isAuthorPro
                        ? 'Tandai episode sebagai terjadwal (Scheduled).'
                        : 'Khusus pelanggan Author Pro. Ketuk untuk membuka.',
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: isScheduled,
                  activeTrackColor: tokens.accent,
                  onChanged: (val) {
                    if (!MoneyRules.current.isAuthorPro) {
                      Navigator.pop(ctx);
                      AuthorProPaywall.showGate(
                        context,
                        featureTitle: 'Penjadwalan Rilis Episode Otomatis',
                        description:
                            'Fitur penjadwalan rilis episode otomatis hanya tersedia untuk pelanggan Author Pro.',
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
                    decoration: const InputDecoration(
                      labelText: 'Harga (Koin)',
                      prefixIcon: Icon(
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
                label: 'Simpan Pengaturan',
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
                          const SnackBar(
                            content: Text('Pengaturan episode disimpan!'),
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
                    ? 'Episode diterbitkan. Terbitkan juga serinya agar terlihat oleh pembaca.'
                    : 'Episode berhasil diterbitkan.',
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
            SnackBar(content: Text(body['message'] ?? 'Gagal publish')),
          );
        }
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _deleteEpisode(_EpisodeDraft episode, int index) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Hapus Episode?'),
        content: Text(
          'Apakah kamu yakin ingin menghapus "${episode.title}"? Semua halaman akan ikut terhapus.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hapus', style: TextStyle(color: Colors.red)),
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
            const SnackBar(content: Text('Gagal menghapus episode')),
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
  final VoidCallback onSettings;
  final VoidCallback onAi;
  final VoidCallback? onPublish;
  final VoidCallback onDelete;

  const _EpisodeTile({
    required this.episode,
    required this.tokens,
    required this.onTap,
    required this.onEdit,
    required this.onSettings,
    required this.onAi,
    required this.onPublish,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    Color statusColor;
    String statusText;
    switch (episode.status) {
      case 'published':
        statusColor = Colors.green[700]!;
        statusText = 'Published';
        break;
      case 'scheduled':
        statusColor = Colors.orange[800]!;
        statusText = 'Scheduled';
        break;
      default:
        statusColor = Colors.grey[600]!;
        statusText = 'Draft';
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
        child: Row(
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
                            ? 'Tautan eksternal | ${episode.externalReviewStatus == 'approved'
                                  ? 'Disetujui'
                                  : episode.externalReviewStatus == 'rejected'
                                  ? 'Perlu perbaikan'
                                  : 'Menunggu peninjauan'}'
                            : '${episode.pagesCount} halaman',
                        style: TextStyle(
                          fontSize: 11,
                          color: tokens.textSecondary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (episode.isPremium)
                        PopTag(
                          label: '${episode.coinPrice} Coins',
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
              tooltip: 'Edit Pages',
            ),
            // Settings button
            PopupMenuButton<String>(
              tooltip: 'Aksi episode',
              icon: Icon(Icons.more_horiz, color: tokens.textSecondary),
              onSelected: (action) {
                if (action == 'ai') {
                  onAi();
                } else {
                  onSettings();
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'ai',
                  child: Text('Diskusi dan ingatan episode'),
                ),
                PopupMenuItem(
                  value: 'settings',
                  child: Text('Pengaturan episode'),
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
                tooltip: 'Publish',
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
      ),
    );
  }
}
