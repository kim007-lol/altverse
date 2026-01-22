import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/routing/classic_playground_route.dart';
import '../../../core/services/api_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/pop_panel.dart';
import '../../reader/widgets/modern_phone_player.dart';
import 'create_series_screen.dart';
import 'episode_management_screen.dart';

/// AU Studio Hub:
/// Context-First creator hub without orphan drafts. Authors pick an existing
/// series to manage/write episodes in AU Classic Canvas or AU Modern Phone
/// Studio, or create a brand-new series with Format Gate.
class AuBuilderPlaceholderScreen extends StatefulWidget {
  const AuBuilderPlaceholderScreen({super.key});

  @override
  State<AuBuilderPlaceholderScreen> createState() =>
      _AuBuilderPlaceholderScreenState();
}

class _AuBuilderPlaceholderScreenState
    extends State<AuBuilderPlaceholderScreen> {
  static const List<String> _heroAppKeys = [
    'whatsapp',
    'instagram',
    'x',
    'messages',
    'notes',
    'photos',
    'phone',
    'music',
  ];

  bool _isLoading = true;
  String? _loadError;
  List<dynamic> _seriesList = [];

  @override
  void initState() {
    super.initState();
    final cached = ApiService.getCached(ApiEndpoints.authorSeries);
    if (cached != null && cached.success && cached.payload is List) {
      _seriesList = List<dynamic>.from(cached.payload as List);
      _isLoading = false;
    }
    _loadMySeries();
  }

  Future<void> _loadMySeries() async {
    if (!mounted) return;
    if (_seriesList.isEmpty && mounted) {
      setState(() => _isLoading = true);
    }
    try {
      final res = await ApiService.get(
        ApiEndpoints.authorSeries,
        forceRefresh: true,
      );
      if (res.success && mounted) {
        setState(() {
          _seriesList = res.payload is List
              ? List<dynamic>.from(res.payload as List)
              : [];
          _isLoading = false;
          _loadError = null;
        });
      } else if (mounted) {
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

  Future<void> _openSeriesEpisodes(
    int id,
    String title, {
    required bool autoCreateNextEpisode,
  }) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => EpisodeManagementScreen(
          seriesId: id,
          seriesTitle: title,
          autoCreateNextEpisode: autoCreateNextEpisode,
        ),
      ),
    );
    _loadMySeries();
  }

  Widget _buildHeroCard(AppThemeTokens tokens, AppStrings s) {
    return PopPanel(
      padding: const EdgeInsets.all(16),
      borderRadius: tokens.cardRadius,
      shadowOffset: const Offset(3, 3),
      backgroundColor: tokens.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              PopTag(
                label: s.tr('CREATOR WORKSPACE', 'RUANG KREATOR'),
                isAccent: true,
                fontSize: 9.5,
              ),
              Text(
                s.tr(
                  '${_seriesList.length} series ready',
                  '${_seriesList.length} series siap',
                ),
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: tokens.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            s.tr(
              'Build Interactive AU Worlds',
              'Bangun Dunia AU Interaktif',
            ),
            style: TextStyle(
              fontFamily: tokens.displayFamily,
              fontWeight: FontWeight.w800,
              fontSize: 20,
              height: 1.15,
              color: tokens.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            s.tr(
              'Choose a series below to manage drafts, open AU Classic Chat Canvas, or craft a full iOS-style AU Modern Phone story.',
              'Pilih series di bawah untuk kelola draf, buka Kanvas Chat AU Classic, atau racik cerita HP iOS AU Modern.',
            ),
            style: TextStyle(
              fontSize: 12.5,
              height: 1.4,
              color: tokens.textSecondary,
            ),
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(
              color: tokens.background,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: tokens.border.withValues(alpha: 0.65),
                width: 1.2,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.tr(
                    'BUILT-IN STORY APPS',
                    'APLIKASI CERITA BAWAAN',
                  ),
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.7,
                    color: tokens.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (var i = 0; i < _heroAppKeys.length; i++) ...[
                        IosRealAppIcon(appKey: _heroAppKeys[i], size: 34),
                        if (i < _heroAppKeys.length - 1)
                          const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          PopButton(
            label: s.tr(
              'Create New AU Series (Choose Classic / Modern)',
              'Buat Series AU Baru (Pilih Klasik / Modern)',
            ),
            icon: Icons.add_circle_outline_rounded,
            isPrimary: true,
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const CreateSeriesScreen()),
              );
              _loadMySeries();
            },
          ),
          const SizedBox(height: 10),
          PopButton(
            label: s.tr(
              'Try AU Classic & resume Playground draft',
              'Coba AU Classic dan lanjutkan draf Playground',
            ),
            icon: Icons.chat_bubble_outline_rounded,
            onPressed: () => context.push(classicPlaygroundPath),
          ),
        ],
      ),
    );
  }

  Widget _buildFormatShowcase(AppThemeTokens tokens, AppStrings s) {
    return Row(
      children: [
        Expanded(
          child: PopPanel(
            padding: const EdgeInsets.all(12),
            borderRadius: tokens.cardRadius,
            shadowOffset: const Offset(2, 2),
            backgroundColor: tokens.surface,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    IosRealAppIcon(appKey: 'whatsapp', size: 24),
                    SizedBox(width: 6),
                    IosRealAppIcon(appKey: 'x', size: 24),
                    SizedBox(width: 6),
                    IosRealAppIcon(appKey: 'instagram', size: 24),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  s.tr('AU Classic', 'AU Klasik'),
                  style: TextStyle(
                    fontFamily: tokens.displayFamily,
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                    color: tokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  s.tr(
                    'Chat, X threads, IG posts & slides.',
                    'Chat, thread X, post IG & slide.',
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: tokens.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: PopPanel(
            padding: const EdgeInsets.all(12),
            borderRadius: tokens.cardRadius,
            shadowOffset: const Offset(2, 2),
            backgroundColor: tokens.surface,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    IosRealAppIcon(appKey: 'messages', size: 24),
                    SizedBox(width: 6),
                    IosRealAppIcon(appKey: 'notes', size: 24),
                    SizedBox(width: 6),
                    IosRealAppIcon(appKey: 'phone', size: 24),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'AU Modern',
                  style: TextStyle(
                    fontFamily: tokens.displayFamily,
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                    color: tokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  s.tr(
                    'Full phone OS, lockscreen & scenes.',
                    'HP penuh, lockscreen & adegan.',
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: tokens.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final s = context.strings;

    return Scaffold(
      backgroundColor: tokens.background,
      appBar: AppBar(
        backgroundColor: tokens.background,
        elevation: 0,
        title: Text(
          s.auBuilderTitle,
          style: TextStyle(
            fontFamily: tokens.displayFamily,
            fontWeight: FontWeight.w800,
            fontSize: 18,
            color: tokens.textPrimary,
          ),
        ),
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: tokens.accent))
          : RefreshIndicator(
              onRefresh: _loadMySeries,
              color: tokens.accent,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (_loadError != null) ...[
                    PopPanel(
                      padding: const EdgeInsets.all(14),
                      borderRadius: tokens.cardRadius,
                      shadowOffset: const Offset(2, 2),
                      backgroundColor: tokens.surface,
                      child: Column(
                        children: [
                          Text(_loadError!, textAlign: TextAlign.center),
                          const SizedBox(height: 6),
                          TextButton(
                            onPressed: _loadMySeries,
                            child: Text(s.retry),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  _buildHeroCard(tokens, s),
                  const SizedBox(height: 14),
                  _buildFormatShowcase(tokens, s),
                  const SizedBox(height: 18),
                  PopSectionTitle(
                    title: s.tr(
                      'Your Series Workspace',
                      'Daftar Series Kamu',
                    ),
                    subtitle: s.tr(
                      'Tap a series to manage episodes, or tap + Ep to start the next draft right away.',
                      'Ketuk series untuk kelola episode, atau ketuk + Ep untuk langsung mulai draf berikutnya.',
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (_loadError != null)
                    const SizedBox.shrink()
                  else if (_seriesList.isEmpty)
                    PopPanel(
                      padding: const EdgeInsets.all(24),
                      borderRadius: tokens.cardRadius,
                      shadowOffset: const Offset(2, 2),
                      backgroundColor: tokens.surface,
                      child: Column(
                        children: [
                          const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              IosRealAppIcon(appKey: 'whatsapp', size: 32),
                              SizedBox(width: 8),
                              IosRealAppIcon(appKey: 'messages', size: 32),
                              SizedBox(width: 8),
                              IosRealAppIcon(appKey: 'notes', size: 32),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            s.tr(
                              'You have no series yet. Tap the button above to create your first series.',
                              'Kamu belum memiliki series. Ketuk tombol di atas untuk membuat series pertamamu.',
                            ),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              color: tokens.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    ..._seriesList.map((raw) {
                      final series = raw is Map ? raw : const {};
                      final id = (series['id'] as num?)?.toInt();
                      final title =
                          (series['title'] ?? s.tr('Untitled', 'Tanpa Judul'))
                              .toString();
                      final auType = (series['au_type'] ?? 'classic')
                          .toString()
                          .toLowerCase();
                      final isModern = auType == 'modern';
                      final epCount =
                          (series['episodes_count'] as num?)?.toInt() ?? 0;

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: PopPanel(
                          onTap: id == null
                              ? null
                              : () => _openSeriesEpisodes(
                                    id,
                                    title,
                                    autoCreateNextEpisode: false,
                                  ),
                          padding: const EdgeInsets.all(14),
                          borderRadius: tokens.cardRadius,
                          shadowOffset: const Offset(2.5, 2.5),
                          backgroundColor: tokens.surface,
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: tokens.background,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: tokens.border,
                                    width: 1.5,
                                  ),
                                ),
                                child: IosRealAppIcon(
                                  appKey: isModern ? 'messages' : 'whatsapp',
                                  size: 34,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily: tokens.displayFamily,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 14.5,
                                        color: tokens.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        PopTag(
                                          label: isModern
                                              ? 'AU MODERN'
                                              : s.tr('AU CLASSIC', 'AU KLASIK'),
                                          isAccent: isModern,
                                          fontSize: 9,
                                        ),
                                        Text(
                                          s.tr(
                                            '$epCount episodes',
                                            '$epCount episode',
                                          ),
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w600,
                                            color: tokens.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              if (id != null)
                                Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(10),
                                    onTap: () => _openSeriesEpisodes(
                                      id,
                                      title,
                                      autoCreateNextEpisode: true,
                                    ),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: tokens.accent
                                            .withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: tokens.border,
                                          width: 1.2,
                                        ),
                                      ),
                                      child: Text(
                                        '+ Ep ${epCount + 1}',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          color: tokens.accent,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              Icon(
                                Icons.arrow_forward_rounded,
                                size: 18,
                                color: tokens.textPrimary,
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                ],
              ),
            ),
    );
  }
}
