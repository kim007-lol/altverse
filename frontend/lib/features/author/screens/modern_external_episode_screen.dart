import 'package:flutter/material.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/services/api_service.dart';
import '../../reader/widgets/external_link_reader.dart';
import '../widgets/episode_music_picker.dart';
import '../widgets/ai_story_partner_sheet.dart';

class ModernExternalEpisodeScreen extends StatefulWidget {
  const ModernExternalEpisodeScreen({
    super.key,
    required this.seriesId,
    this.episodeId,
    this.initialTitle = '',
    this.initialUrl = '',
    this.initialReviewStatus = 'pending_review',
    this.initialCoinPrice = 0,
  });
  final int seriesId;
  final int? episodeId;
  final String initialTitle, initialUrl, initialReviewStatus;
  final int initialCoinPrice;
  @override
  State<ModernExternalEpisodeScreen> createState() =>
      _ModernExternalEpisodeScreenState();
}

class _ModernExternalEpisodeScreenState
    extends State<ModernExternalEpisodeScreen> {
  late final TextEditingController _title, _url, _price;
  int? _id;
  int _revision = 0;
  bool _busy = false, _loading = false, _loadFailed = false;
  String _savedTitle = '', _savedUrl = '', _savedPrice = '';
  String _error = '',
      _review = '',
      _reviewReason = '',
      _notice = '',
      _checkedUrl = '';
  @override
  void initState() {
    super.initState();
    _id = widget.episodeId;
    _title = TextEditingController(text: widget.initialTitle);
    _url = TextEditingController(text: widget.initialUrl);
    _price = TextEditingController(text: '${widget.initialCoinPrice}');
    _review = widget.initialReviewStatus;
    _load();
  }

  Future<void> _load() async {
    if (_id == null) return;
    setState(() {
      _loading = true;
      _loadFailed = false;
      _error = '';
    });
    try {
      final response = await ApiService.get(
        ApiEndpoints.authorEpisodeUpdate(_id!),
        forceRefresh: true,
      );
      if (!mounted) return;
      if (!response.success || response.payload is! Map) {
        throw Exception(response.message);
      }
      final data = response.payload as Map;
      setState(() {
        _title.text = _savedTitle = '${data['title'] ?? _title.text}';
        _url.text = _savedUrl = '${data['external_url'] ?? _url.text}';
        _price.text = _savedPrice = '${data['coin_price'] ?? _price.text}';
        _review = '${data['external_review_status'] ?? _review}';
        _reviewReason = '${data['external_review_reason'] ?? ''}';
        _revision = (data['external_revision'] as num?)?.toInt() ?? 0;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _loadFailed = true;
          _error = error.toString().replaceFirst('Exception: ', '');
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool get _disabled => _busy || _loading || _loadFailed;
  bool get _hasUnsavedChanges =>
      _title.text.trim() != _savedTitle ||
      _url.text.trim() != _savedUrl ||
      _price.text.trim() != _savedPrice;
  @override
  void dispose() {
    _title.dispose();
    _url.dispose();
    _price.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() task) async {
    if (_disabled) return;
    setState(() {
      _busy = true;
      _error = '';
      _notice = '';
    });
    try {
      await task();
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error.toString().replaceFirst('Exception: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _validUrl() {
    final url = _url.text.trim();
    if (safeExternalStoryUri(url) == null) {
      throw Exception('Tempel tautan cerita publik HTTPS yang aman.');
    }
    return url;
  }

  Future<void> _check() => _run(() async {
    final url = _validUrl();
    final response = await ApiService.post(
      'author/episodes/check-external-url',
      body: {'external_url': url},
    );
    if (!response.success || response.payload is! Map) {
      throw Exception(response.message);
    }
    if (!mounted || _url.text.trim() != url) return;
    final data = response.payload as Map;
    setState(() {
      _checkedUrl = url;
      _notice = data['embeddable'] == true
          ? 'Tautan dapat dicoba langsung di Web dan aplikasi. Tetap menunggu peninjauan sebelum terbit.'
          : 'Tautan dapat dibuka di aplikasi. Web menyediakan tombol buka sumber jika situs menolak tampilan langsung.';
    });
  });
  Future<void> _save() => _run(() async {
    final url = _validUrl();
    final title = _title.text.trim();
    final price = int.tryParse(_price.text.trim());
    if (title.isEmpty || title.length > 512) {
      throw Exception('Isi judul episode, maksimal 512 karakter.');
    }
    if (price == null || price < 0) {
      throw Exception('Harga koin harus berupa angka 0 atau lebih.');
    }
    final body = {
      'title': title,
      'modern_source_type': 'external_link',
      'external_url': url,
      'coin_price': price,
      if (_id != null) 'expected_external_revision': _revision,
    };
    final response = _id == null
        ? await ApiService.post(
            ApiEndpoints.authorEpisodes(widget.seriesId),
            body: body,
          )
        : await ApiService.patch(
            ApiEndpoints.authorEpisodeUpdate(_id!),
            body: body,
          );
    if (!response.success || response.payload is! Map) {
      throw Exception(response.message);
    }
    final data = response.payload as Map;
    final id = (data['id'] as num?)?.toInt() ?? _id;
    if (id == null) {
      throw Exception('Draf belum terkonfirmasi. Muat ulang daftar episode.');
    }
    if (!mounted) return;
    setState(() {
      _id = id;
      _revision = (data['external_revision'] as num?)?.toInt() ?? _revision;
      _savedTitle = title;
      _savedUrl = _url.text = '${data['external_url'] ?? url}';
      _price.text = _savedPrice = '$price';
      _review = '${data['external_review_status'] ?? 'pending_review'}';
      _reviewReason = '${data['external_review_reason'] ?? ''}';
      _notice = _review == 'approved'
          ? 'Perubahan tersimpan.'
          : 'Draf tersimpan. Tautan menunggu peninjauan sebelum diterbitkan.';
    });
  });
  Future<void> _publish() => _run(() async {
    if (_id == null || _review != 'approved' || _hasUnsavedChanges) return;
    final response = await ApiService.post(
      ApiEndpoints.authorEpisodePublish(_id!),
      body: {},
    );
    if (!response.success) throw Exception(response.message);
    if (mounted) setState(() => _notice = 'Episode diterbitkan.');
  });
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Tautan AU Modern'),
      actions: [
        IconButton(
          tooltip: 'Ingatan dan kelanjutan AI',
          onPressed: _id != null && !_disabled && !_hasUnsavedChanges
              ? () => AiStoryPartnerSheet.show(
                  context,
                  seriesId: widget.seriesId,
                  episodeId: _id,
                  sourceOnly: true,
                )
              : null,
          icon: const Icon(Icons.psychology_outlined),
        ),
      ],
    ),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Gunakan tautan publik karya yang kamu miliki atau berhak tampilkan. Pembaca tetap dapat memberi suka dan komentar di Altverse.',
          ),
          const SizedBox(height: 16),
          if (_loading) const LinearProgressIndicator(),
          TextField(
            controller: _title,
            enabled: !_disabled,
            maxLength: 512,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Judul episode',
              border: OutlineInputBorder(),
            ),
          ),
          TextField(
            controller: _url,
            enabled: !_disabled,
            keyboardType: TextInputType.url,
            onChanged: (_) => setState(() {
              _checkedUrl = '';
            }),
            decoration: const InputDecoration(
              labelText: 'Tautan cerita HTTPS',
              hintText: 'https://...',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _disabled ? null : _check,
            icon: const Icon(Icons.verified_user_outlined),
            label: const Text('Cek tautan'),
          ),
          Text(
            _checkedUrl.isNotEmpty
                ? 'Pemeriksaan teknis selesai. Persetujuan sumber tetap diperlukan.'
                : 'Tautan baru atau tautan yang berubah perlu ditinjau sebelum terbit.',
            style: const TextStyle(fontSize: 12),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _price,
            enabled: !_disabled,
            keyboardType: TextInputType.number,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Harga koin (0 = gratis)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Harga koin melindungi akses episode di Altverse. Situs sumber yang publik tetap dapat dibuka atau dibagikan di luar Altverse.',
            style: TextStyle(fontSize: 12),
          ),
          if (_error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                _error,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          if (_loadFailed)
            OutlinedButton(
              onPressed: _loading ? null : _load,
              child: const Text('Muat ulang episode'),
            ),
          if (_notice.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_notice),
            ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _disabled ? null : _save,
            child: Text(_busy ? 'Memproses...' : 'Simpan draf tautan'),
          ),
          if (_id != null && !_loading && !_loadFailed) ...[
            const SizedBox(height: 12),
            Text(
              'Status sumber: ${_url.text.trim() != _savedUrl
                  ? 'Perubahan tautan perlu ditinjau'
                  : _review == 'approved'
                  ? 'Disetujui'
                  : _review == 'rejected'
                  ? 'Perlu diperbaiki'
                  : 'Menunggu peninjauan'}',
            ),
            EpisodeMusicPicker(episodeId: _id!),
            if (_reviewReason.isNotEmpty && _url.text.trim() == _savedUrl)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text('Catatan peninjauan: $_reviewReason'),
              ),
            if (_hasUnsavedChanges)
              const Text('Simpan perubahan sebelum menerbitkan episode.'),
            OutlinedButton(
              onPressed:
                  !_disabled && !_hasUnsavedChanges && _review == 'approved'
                  ? _publish
                  : null,
              child: const Text('Terbitkan episode'),
            ),
          ],
        ],
      ),
    ),
  );
}
