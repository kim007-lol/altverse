import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/routing/classic_playground_route.dart';
import '../../../core/services/api_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/pop_panel.dart';
import 'create_series_screen.dart';
import 'episode_management_screen.dart';

/// AU Studio Hub (menggantikan layar Coming Soon lama):
/// Memastikan alur Context-First tanpa orphan draft - penulis memilih series
/// yang ada untuk langsung menulis episode di Kanvas AU Classic / Studio HP AU
/// Modern, atau membuat series baru dengan Format Gate.
class AuBuilderPlaceholderScreen extends StatefulWidget {
  const AuBuilderPlaceholderScreen({super.key});

  @override
  State<AuBuilderPlaceholderScreen> createState() =>
      _AuBuilderPlaceholderScreenState();
}

class _AuBuilderPlaceholderScreenState
    extends State<AuBuilderPlaceholderScreen> {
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
      final res = await ApiService.get(ApiEndpoints.authorSeries);
      if (res.success && mounted) {
        setState(() {
          _seriesList = res.payload is List ? List<dynamic>.from(res.payload as List) : [];
          _isLoading = false;
          _loadError = null;
        });
      } else if (mounted) {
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

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);

    return Scaffold(
      backgroundColor: tokens.background,
      appBar: AppBar(
        backgroundColor: tokens.background,
        elevation: 0,
        title: Text(
          'AU Studio Hub',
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
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const PopSectionTitle(
                  title: 'Pilih Konteks Series (Tanpa Draft Yatim)',
                  subtitle:
                      'Pilih series di bawah untuk langsung menulis episode baru di Kanvas AU Classic atau Studio HP AU Modern.',
                ),
                const SizedBox(height: 14),
                PopButton(
                  label: 'Coba AU Classic dan lanjutkan draf Playground',
                  icon: Icons.chat_bubble_outline_rounded,
                  onPressed: () => context.push(classicPlaygroundPath),
                ),
                const SizedBox(height: 10),
                PopButton(
                  label: 'Buat Series AU Baru (Pilih Klasik / Modern)',
                  icon: Icons.add_circle_outline_rounded,
                  isPrimary: true,
                  onPressed: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const CreateSeriesScreen()),
                    );
                    _loadMySeries();
                  },
                ),
                const SizedBox(height: 18),
                if (_loadError != null)
                  PopPanel(
                    child: Column(
                      children: [
                        Text(_loadError!, textAlign: TextAlign.center),
                        TextButton(onPressed: _loadMySeries, child: const Text('Coba lagi')),
                      ],
                    ),
                  )
                else if (_seriesList.isEmpty)
                  PopPanel(
                    padding: const EdgeInsets.all(24),
                    borderRadius: tokens.cardRadius,
                    shadowOffset: const Offset(2, 2),
                    backgroundColor: tokens.surface,
                    child: Text(
                      'Kamu belum memiliki series. Ketuk tombol di atas untuk membuat series pertamamu.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: tokens.textSecondary,
                      ),
                    ),
                  )
                else
                  ..._seriesList.map((raw) {
                    final s = raw is Map ? raw : const {};
                    final id = s['id'] as int?;
                    final title = (s['title'] ?? 'Untitled').toString();
                    final auType =
                        (s['au_type'] ?? 'classic').toString().toLowerCase();
                    final epCount = (s['episodes_count'] ?? 0) as int;

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: PopPanel(
                        onTap: id == null
                            ? null
                            : () async {
                                await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => EpisodeManagementScreen(
                                      seriesId: id,
                                      seriesTitle: title,
                                      autoCreateNextEpisode: true,
                                    ),
                                  ),
                                );
                                _loadMySeries();
                              },
                        padding: const EdgeInsets.all(14),
                        borderRadius: tokens.cardRadius,
                        shadowOffset: const Offset(2.5, 2.5),
                        backgroundColor: tokens.surface,
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: tokens.accent.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                    color: tokens.border, width: 1.5),
                              ),
                              child: Icon(
                                auType == 'modern'
                                    ? Icons.smartphone_rounded
                                    : Icons.forum_outlined,
                                color: tokens.accent,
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
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14,
                                      color: tokens.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    children: [
                                      PopTag(
                                        label: auType == 'modern'
                                            ? 'AU MODERN'
                                            : 'AU KLASIK',
                                        isAccent: auType == 'modern',
                                        fontSize: 9,
                                      ),
                                      Text(
                                        'Tulis Episode ${epCount + 1}',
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
                            Icon(Icons.arrow_forward_rounded,
                                size: 18, color: tokens.textPrimary),
                          ],
                        ),
                      ),
                    );
                  }),
              ],
            ),
    );
  }
}
