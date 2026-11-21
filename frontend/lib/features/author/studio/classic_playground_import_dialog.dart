import 'package:flutter/material.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/services/api_service.dart';
import 'classic_local_draft.dart';

class ClassicPlaygroundImportDialog extends StatefulWidget {
  const ClassicPlaygroundImportDialog({super.key});
  @override
  State<ClassicPlaygroundImportDialog> createState() =>
      _ClassicPlaygroundImportDialogState();
}

class _ClassicPlaygroundImportDialogState
    extends State<ClassicPlaygroundImportDialog> {
  List<Map<String, dynamic>> _series = [], _episodes = [];
  int _seriesId = 0, _episodeId = 0;
  bool _loading = true;
  String? _error;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _loadSeries();
  }

  Future<void> _loadSeries() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final result = await ApiService.get(
      ApiEndpoints.authorSeries,
      forceRefresh: true,
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (result.success) {
        _series = classicPlaygroundList(
          result.payload,
          'series',
        ).where((row) => row['au_type'] == 'classic').toList();
      } else {
        _error = 'Daftar karya belum dapat dimuat. Coba lagi.';
      }
    });
  }

  Future<void> _selectSeries(int id) async {
    final request = ++_request;
    setState(() {
      _seriesId = id;
      _episodeId = 0;
      _episodes = [];
      _error = null;
      _loading = id > 0;
    });
    if (id == 0) return;
    final result = await ApiService.get(
      ApiEndpoints.authorEpisodes(id),
      forceRefresh: true,
    );
    if (!mounted || request != _request) return;
    setState(() {
      _loading = false;
      if (result.success) {
        _episodes = classicPlaygroundList(result.payload, 'episodes');
      } else {
        _error =
            'Daftar episode belum dapat dimuat. Pilih ulang karya untuk mencoba lagi.';
      }
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Simpan draf Playground'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Pilih karya baru atau karya Classic yang sudah ada. Episode yang sudah berisi slide tetap dilindungi.',
          ),
          const SizedBox(height: 16),
          if (_loading) const LinearProgressIndicator(),
          DropdownButtonFormField<int>(
            initialValue: _seriesId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Karya tujuan'),
            items: [
              const DropdownMenuItem(value: 0, child: Text('Buat karya baru')),
              for (final series in _series)
                DropdownMenuItem(
                  value: series['id'] as int,
                  child: Text(
                    series['title']?.toString() ?? 'Karya',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: _loading ? null : (value) => _selectSeries(value ?? 0),
          ),
          if (_seriesId > 0)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: DropdownButtonFormField<int>(
                key: ValueKey('$_seriesId:$_episodeId'),
                initialValue: _episodeId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Episode tujuan'),
                items: [
                  const DropdownMenuItem(
                    value: 0,
                    child: Text('Buat episode baru'),
                  ),
                  for (final episode in _episodes.where(
                    (row) => row['status']?.toString().toLowerCase() == 'draft',
                  ))
                    DropdownMenuItem(
                      value: episode['id'] as int,
                      child: Text(
                        'Episode ${episode['episode_number']}: ${episode['title']}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: _loading
                    ? null
                    : (value) => setState(() => _episodeId = value ?? 0),
              ),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          if (_error != null && _seriesId == 0)
            TextButton(onPressed: _loadSeries, child: const Text('Coba lagi')),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
      FilledButton(
        onPressed: _loading || _error != null
            ? null
            : () {
                final number = _episodeId > 0
                    ? (_episodes.firstWhere(
                                    (row) => row['id'] == _episodeId,
                                  )['episode_number']
                                  as num?)
                              ?.toInt() ??
                          1
                    : _episodes.fold<int>(0, (largest, row) {
                            final n =
                                (row['episode_number'] as num?)?.toInt() ?? 0;
                            return largest > n ? largest : n;
                          }) +
                          1;
                Navigator.pop(context, (
                  seriesId: _seriesId,
                  episodeId: _episodeId > 0 ? _episodeId : null,
                  episodeNumber: number,
                ));
              },
        child: const Text('Lanjutkan ke Studio'),
      ),
    ],
  );
}
