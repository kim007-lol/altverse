import 'classic_fase6_logic.dart';
import 'classic_panel_tokens.dart';
import 'classic_studio_logic.dart';

class ClassicSearchLogic {
  ClassicSearchLogic._();

  static const int maxSuggestions = 8;
  static const int maxSearchResults = 8;

  static bool isSearchMode(String? mode) =>
      (mode ?? '').trim().toLowerCase() == 'search';

  static bool isSearchSkin(String? skin) =>
      (skin ?? '').trim().toLowerCase() == 'google_search';

  static Map<String, dynamic> extractGoogleSearchDoc(
    Map<String, dynamic>? docJson,
  ) {
    final d = docJson ?? const <String, dynamic>{};
    final rawSuggestions = (d['suggestions'] as List?) ?? const [];
    final suggestions = rawSuggestions
        .map((e) => ClassicFase6Logic.sanitizeText(e, maxLen: 120))
        .where((s) => s.isNotEmpty)
        .take(maxSuggestions)
        .toList();

    final rawResults = (d['searchResults'] as List?) ?? const [];
    final searchResults = rawResults
        .whereType<Map>()
        .take(maxSearchResults)
        .map((r) {
          final siteName = ClassicFase6Logic.sanitizeText(
            r['siteName'] ?? 'Portal Berita',
            maxLen: 64,
          );
          final displayUrl = ClassicFase6Logic.sanitizeText(
            r['displayUrl'] ?? 'berita-fiktif.id > nasional',
            maxLen: 120,
          );
          final title = ClassicFase6Logic.sanitizeText(
            r['title'] ?? 'Hasil Pencarian',
            maxLen: 140,
          );
          final snippet = ClassicFase6Logic.sanitizeText(
            r['snippet'] ?? '',
            maxLen: 260,
          );
          final time = ClassicFase6Logic.sanitizeText(
            r['time'] ?? '',
            maxLen: 32,
          );
          return <String, dynamic>{
            'id': ClassicFase6Logic.sanitizeText(
              r['id'] ?? ClassicStudioLogic.makeUid('sr'),
              maxLen: 40,
            ),
            'siteName': siteName.isEmpty ? 'Portal Berita' : siteName,
            'displayUrl': displayUrl.isEmpty
                ? 'berita-fiktif.id > artikel'
                : displayUrl,
            'title': title.isEmpty ? 'Hasil Pencarian' : title,
            'snippet': snippet,
            'time': time,
          };
        })
        .toList();

    final query = ClassicFase6Logic.sanitizeText(
      d['query'] ?? 'siapa pemilik gedung niskala jakarta',
      maxLen: 140,
    );

    return {
      'query': query,
      'showSuggestions': d['showSuggestions'] == true,
      'suggestions': suggestions,
      'searchResults': searchResults,
    };
  }

  static Map<String, dynamic> createStarterPanel({
    String theme = 'light',
    String aspectRatio = '4:5',
    String watermarkText = ClassicPanelTokens.defaultWatermark,
    int sortOrder = 1,
  }) {
    return {
      'client_uid': ClassicStudioLogic.makeUid('search'),
      'sort_order': sortOrder,
      'mode': 'search',
      'skin': 'google_search',
      'theme': theme == 'dark' ? 'dark' : 'light',
      'aspect_ratio': ClassicPanelTokens.ratioSpec(aspectRatio).ratio,
      'needs_rerender': true,
      'doc_json': {
        'watermarkText': ClassicPanelTokens.clampWatermarkText(watermarkText),
        'showWatermark': true,
        'showStatusBar': true,
        'statusBar': {'time': '21:15', 'network': '5G', 'battery': 84},
        'query': 'siapa pemilik gedung niskala jakarta',
        'showSuggestions': false,
        'suggestions': [
          'siapa pemilik gedung niskala jakarta',
          'siapa pemilik gedung niskala sekarang',
          'kasus lantai 14 gedung niskala 2021',
        ],
        'searchResults': [
          {
            'id': ClassicStudioLogic.makeUid('sr'),
            'siteName': 'Warta Bisnis Fiktif',
            'displayUrl': 'wartabisnis.example > profil > niskala-group',
            'title': 'Profil Grup Niskala dan Ekspansi Properti di Jakarta Selatan',
            'snippet':
                'Gedung Niskala resmi diakuisisi pada pertengahan 2021 oleh konsorsium yang dipimpin keluarga Pratama.',
            'time': '12 Mei 2024',
          },
          {
            'id': ClassicStudioLogic.makeUid('sr'),
            'siteName': 'Arsip Kota',
            'displayUrl': 'arsipkota.example > direktori > sudirman',
            'title': 'Daftar Tenant dan Riwayat Renovasi Menara Niskala',
            'snippet':
                'Lantai 14 hingga 16 tercatat digunakan sebagai kantor divisi kreatif serta ruang rapat terbatas.',
            'time': '3 hari lalu',
          },
          {
            'id': ClassicStudioLogic.makeUid('sr'),
            'siteName': 'Forum Diskusi Karier',
            'displayUrl': 'forumkarier.example > ulasan > pt-niskala',
            'title': 'Ulasan Pengalaman Kerja di PT Niskala Media Fiktif',
            'snippet':
                'Lingkungan kerja cepat dan ketat soal kerahasiaan proyek klien besar di akhir kuartal.',
            'time': '1 bulan lalu',
          },
        ],
      },
    };
  }
}
