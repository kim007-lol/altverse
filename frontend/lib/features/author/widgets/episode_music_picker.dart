import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/upload_limits.dart';
import '../../reader/widgets/external_link_reader.dart';

/// One episode-owned music control shared by all authoring modes.
class EpisodeMusicPicker extends StatefulWidget {
  const EpisodeMusicPicker({
    super.key,
    required this.episodeId,
    this.initialPath,
    this.initialTitle,
    this.onSaved,
  });
  final int episodeId;
  final String? initialPath, initialTitle;
  final void Function(String path, String title)? onSaved;
  @override
  State<EpisodeMusicPicker> createState() => _EpisodeMusicPickerState();
}

class _EpisodeMusicPickerState extends State<EpisodeMusicPicker> {
  final _url = TextEditingController(), _title = TextEditingController();
  AudioPlayer? _preview;
  bool _busy = false,
      _loaded = false,
      _playing = false,
      _loading = false,
      _loadFailed = false;
  int _generation = 0, _editVersion = 0;
  String _error = '', _savedPath = '';

  @override
  void initState() {
    super.initState();
    _url.text = _savedPath = widget.initialPath ?? '';
    _title.text = widget.initialTitle ?? '';
  }

  @override
  void didUpdateWidget(covariant EpisodeMusicPicker old) {
    super.didUpdateWidget(old);
    if (old.episodeId != widget.episodeId) {
      _generation++;
      _preview?.dispose();
      _preview = null;
      _loaded = _playing = _busy = _loading = _loadFailed = false;
      _editVersion = 0;
      _error = '';
      _url.text = _savedPath = widget.initialPath ?? '';
      _title.text = widget.initialTitle ?? '';
    } else if (!_loaded && !_busy && _editVersion == 0) {
      _url.text = _savedPath = widget.initialPath ?? _savedPath;
      _title.text = widget.initialTitle ?? _title.text;
    }
  }

  @override
  void dispose() {
    _generation++;
    _preview?.dispose();
    _url.dispose();
    _title.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_loaded || _busy || _loading) return;
    setState(() {
      _loading = true;
      _loadFailed = false;
      _error = '';
    });
    final id = widget.episodeId;
    final generation = _generation, editVersion = _editVersion;
    try {
      final response = await ApiService.get(
        ApiEndpoints.authorEpisodeUpdate(id),
        forceRefresh: true,
      );
      if (!mounted || id != widget.episodeId || generation != _generation) {
        return;
      }
      if (response.success && response.payload is Map) {
        final data = response.payload as Map;
        setState(() {
          _loaded = true;
          _savedPath = '${data['music_path'] ?? data['music_url'] ?? ''}';
          if (_editVersion == editVersion) {
            _url.text = _savedPath;
            _title.text = '${data['music_title'] ?? ''}';
          }
        });
      } else {
        throw Exception(response.message);
      }
    } catch (_) {
      if (_current(id, generation)) {
        setState(() {
          _loadFailed = true;
          _error =
              'Musik tersimpan belum dapat dimuat. Muat ulang sebelum mengganti atau menghapus musik.';
        });
      }
    } finally {
      if (_current(id, generation)) setState(() => _loading = false);
    }
  }

  bool _current(int id, int generation) =>
      mounted && id == widget.episodeId && generation == _generation;
  Future<bool> _save(String path, String title, int id, int generation) async {
    if (!_current(id, generation)) return false;
    final response = await ApiService.patch(
      ApiEndpoints.authorEpisodeUpdate(id),
      body: {'music_path': path, 'music_title': title},
    );
    if (!response.success) throw Exception(response.message);
    if (!_current(id, generation)) return false;
    await _preview?.stop();
    if (!_current(id, generation)) return false;
    setState(() {
      _url.text = _savedPath = path;
      _title.text = title;
      _playing = false;
      _loaded = true;
      _loadFailed = _loading = false;
    });
    widget.onSaved?.call(path, title);
    return true;
  }

  Future<void> _action(
    Future<void> Function(int id, int generation) action,
  ) async {
    if (_busy) return;
    final id = widget.episodeId, generation = ++_generation;
    setState(() {
      _busy = true;
      _loading = false;
      _error = '';
    });
    try {
      await action(id, generation);
    } catch (error) {
      if (_current(id, generation)) {
        setState(
          () => _error = error.toString().replaceFirst('Exception: ', ''),
        );
      }
    } finally {
      if (_current(id, generation)) setState(() => _busy = false);
    }
  }

  Future<void> _upload() => _action((id, generation) async {
    final limits = await UploadLimits.refresh();
    if (!_current(id, generation)) return;
    final selected = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: limits.acceptedExtensions(audio: true),
    );
    if (selected == null || selected.files.isEmpty || !_current(id, generation)) {
      return;
    }
    final item = selected.files.single;
    if (item.path == null) {
      throw Exception('File tidak dapat dibaca. Pilih ulang musiknya.');
    }
    final file = File(item.path!);
    if (!limits.canSend(true, await file.length())) {
      throw Exception('File musik terlalu besar. Pilih file yang lebih kecil.');
    }
    if (!_current(id, generation)) return;
    final upload = await ApiService.multipart(
      'author/uploads/media',
      fields: {'kind': 'music'},
      files: {'file': file},
    );
    if (!upload.success) throw Exception(upload.message);
    final payload = upload.payload;
    final path = payload is Map
        ? '${payload['path'] ?? payload['key'] ?? ''}'
        : '';
    if (path.isEmpty || !isSafeEpisodeMusic(path)) {
      throw Exception('Musik belum berhasil disimpan. Coba lagi.');
    }
    if (!_current(id, generation)) return;
    await _save(
      path,
      _title.text.trim().isEmpty
          ? item.name.replaceFirst(RegExp(r'\.[^.]+$'), '')
          : _title.text.trim(),
      id,
      generation,
    );
  });
  Future<void> _saveUrl() => _action((id, generation) async {
    final value = _url.text.trim();
    if (value.isEmpty) {
      throw Exception(
        'Tempel URL musik atau pilih Unggah audio. Gunakan Hapus musik untuk melepas musik tersimpan.',
      );
    }
    if (!isSafeEpisodeMusic(value)) {
      throw Exception(
        'Gunakan URL musik HTTPS yang aman atau unggah file audio.',
      );
    }
    await _save(value, _title.text.trim(), id, generation);
  });
  Future<void> _togglePreview() => _action((id, generation) async {
    final path = _savedPath;
    if (path.isEmpty) return;
    final player = _preview ??= AudioPlayer();
    if (_playing) {
      await player.pause();
      if (_current(id, generation)) setState(() => _playing = false);
    } else {
      await player.setUrl(ApiService.getImageUrl(path));
      if (!_current(id, generation)) return;
      setState(() => _playing = true);
      player.play().catchError((Object _) {
        if (_current(id, generation)) {
          setState(() {
            _playing = false;
            _error = 'Pratinjau musik belum dapat diputar.';
          });
        }
      });
    }
  });
  @override
  Widget build(BuildContext context) => ExpansionTile(
    title: const Text('Musik latar'),
    subtitle: const Text('Unggah audio atau tempel URL musik'),
    leading: const Icon(Icons.music_note_outlined),
    onExpansionChanged: (open) {
      if (open) _load();
    },
    childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
    children: [
      if (_loading) const LinearProgressIndicator(),
      TextField(
        controller: _url,
        enabled: !_busy,
        keyboardType: TextInputType.url,
        onChanged: (_) => _editVersion++,
        decoration: const InputDecoration(
          labelText: 'URL musik HTTPS',
          hintText: 'https://...',
          border: OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _title,
        enabled: !_busy,
        maxLength: 255,
        onChanged: (_) => _editVersion++,
        decoration: const InputDecoration(
          labelText: 'Judul musik (opsional)',
          border: OutlineInputBorder(),
        ),
      ),
      if (_error.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            _error,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      if (_loadFailed)
        TextButton(
          onPressed: _busy ? null : _load,
          child: const Text('Muat ulang musik'),
        ),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          OutlinedButton.icon(
            onPressed: _busy ? null : _upload,
            icon: const Icon(Icons.upload_file),
            label: const Text('Unggah audio'),
          ),
          FilledButton(
            onPressed: _busy ? null : _saveUrl,
            child: Text(_busy ? 'Menyimpan...' : 'Simpan musik'),
          ),
          if (_savedPath.isNotEmpty) ...[
            OutlinedButton.icon(
              onPressed: _busy ? null : _togglePreview,
              icon: Icon(_playing ? Icons.pause : Icons.play_arrow),
              label: const Text('Pratinjau'),
            ),
            TextButton(
              onPressed: _busy || _loadFailed
                  ? null
                  : () => _action((id, generation) async {
                      await _save('', '', id, generation);
                    }),
              child: const Text('Hapus musik'),
            ),
          ],
        ],
      ),
      const Padding(
        padding: EdgeInsets.only(top: 8),
        child: Text(
          'Musik disimpan untuk episode ini. Pembaca dapat mematikan musik kapan saja.',
          style: TextStyle(fontSize: 12),
        ),
      ),
    ],
  );
}
