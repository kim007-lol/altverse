import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/auth_provider.dart';
import 'author_pro_screen.dart';
import 'modern_external_episode_screen.dart';
import '../../reader/widgets/modern_phone_player.dart';
import '../models/au_modern_schema.dart';
import '../widgets/au_device_editor.dart';
import '../widgets/au_home_screen_editor.dart';
import '../widgets/episode_music_picker.dart';
import '../modern/modern_document.dart';
import '../modern/modern_editors.dart';
import '../modern/modern_errors.dart';
import '../studio/classic_fase3_ecosystem_logic.dart';
import '../widgets/ai_story_partner_sheet.dart';
import '../widgets/unified_cast_import_sheet.dart';

const List<String> kModernStudioSteps = [
  'Detail cerita',
  'Karakter',
  'Tulis cerita',
  'Coba baca',
  'Terbitkan',
];

abstract class ModernStudioApi {
  Future<ApiResponse> load(int episodeId);
  Future<ApiResponse> save(
    int episodeId,
    Map<String, dynamic> document,
    int revision,
  );
  Future<ApiResponse> publish(int episodeId, int expectedRevision);
  Future<ApiResponse> duplicate(int episodeId, String mode, String title) =>
      Future.value(
        ApiResponse(
          success: false,
          message: 'Duplikasi belum tersedia pada koneksi ini.',
        ),
      );
}

class LiveModernStudioApi implements ModernStudioApi {
  @override
  Future<ApiResponse> load(int id) =>
      ApiService.get(ApiEndpoints.authorModernStudio(id), forceRefresh: true);
  @override
  Future<ApiResponse> save(
    int id,
    Map<String, dynamic> document,
    int revision,
  ) => ApiService.put(
    ApiEndpoints.authorModernStudio(id),
    body: {'document': document, 'expected_revision': revision},
  );
  @override
  Future<ApiResponse> publish(int id, int expectedRevision) => ApiService.post(
    ApiEndpoints.authorEpisodePublish(id),
    body: {'expected_revision': expectedRevision},
  );
  @override
  Future<ApiResponse> duplicate(int id, String mode, String title) =>
      ApiService.post(
        '${ApiEndpoints.authorModernStudio(id)}/duplicate',
        body: {'mode': mode, 'title': title},
      );
}

class ModernStudioScreen extends StatefulWidget {
  const ModernStudioScreen({
    super.key,
    required this.seriesId,
    required this.episodeId,
    required this.episodeTitle,
    this.initialPhoneConfig,
    this.initialAuScript,
    this.initialCharacters,
    this.isAuthorPro = false,
    this.api,
    this.accountId,
  });
  final int seriesId, episodeId;
  final String episodeTitle;
  final dynamic initialPhoneConfig, initialAuScript, initialCharacters;
  final bool isAuthorPro;
  final ModernStudioApi? api;
  final String? accountId;
  @override
  State<ModernStudioScreen> createState() => _ModernStudioScreenState();
}

class _ModernStudioScreenState extends State<ModernStudioScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabs;
  late ModernDocument _doc;
  late ModernStudioApi _api;
  ModernDraftStore? _store;
  Timer? _autosave;
  int _revision = 0,
      _publishedRevision = 0,
      _savedSceneCount = 0,
      _generation = 0,
      _previewGeneration = 0;
  bool _loading = true, _saving = false, _dirty = false, _saveFailed = false;
  bool _serverLoaded = false;
  String _status = 'Memuat draf...', _detail = 'Cerita', _write = 'Adegan';
  Map<String, dynamic>? _recovery;
  String? _account;
  String? _repairScene;
  int _repairRequest = 0;
  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 5, vsync: this);
    _api = widget.api ?? LiveModernStudioApi();
    _doc = ModernDocument.fromLegacy(
      widget.initialPhoneConfig,
      widget.initialAuScript,
      characters: widget.initialCharacters,
      title: widget.episodeTitle,
    );
    _tabs.addListener(() {
      if (!_tabs.indexIsChanging && _tabs.index == 3) {
        setState(() => _previewGeneration++);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    String? account = widget.accountId;
    try {
      account ??= context.read<AuthProvider>().user?['id']?.toString();
    } catch (_) {}
    if (_account == null) {
      _account = account ?? 'preview';
      if (account != null) _store = ModernDraftStore(account, widget.episodeId);
      unawaited(_load());
    } else if (account != null && account != _account) {
      _autosave?.cancel();
      setState(
        () => _status =
            'Akun berubah. Buka ulang Studio; draf lokal tetap tersimpan.',
      );
    }
  }

  @override
  void dispose() {
    _autosave?.cancel();
    if (_dirty && _store != null) unawaited(_store!.save(_doc, _revision));
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final generation = _generation;
    try {
      final response = await _api.load(widget.episodeId);
      if (!mounted) return;
      final data = modernMap(response.payload);
      if (response.success && data['document'] is Map) {
        if (generation == _generation) {
          _serverLoaded = true;
          _doc = ModernDocument(modernMap(data['document']));
          _savedSceneCount = _doc.scenes.length;
          _saveFailed = false;
          _revision = (data['revision'] as num?)?.toInt() ?? 0;
          _publishedRevision =
              (data['published_revision'] as num?)?.toInt() ?? 0;
          _status = 'Tersimpan di server';
        } else {
          _status =
              'Versi server tersedia. Simpan perubahan dengan memeriksa revisi.';
        }
      } else {
        _status = 'Draf awal tersedia. Sinkronisasi server belum berhasil.';
      }
    } catch (_) {
      _status = 'Offline. Perubahan tetap disimpan di perangkat ini.';
    }
    final local = await _store?.load();
    if (!mounted) return;
    if (local != null &&
        local['document'] is Map &&
        jsonEncode(local['document']) != jsonEncode(_doc.json)) {
      _recovery = local;
    }
    setState(() => _loading = false);
  }

  bool get _sameAccount {
    if (widget.accountId != null) return widget.accountId == _account;
    try {
      final current = context.read<AuthProvider>().user?['id']?.toString();
      return current == _account || (current == null && _account == 'preview');
    } catch (_) {
      return _account == 'preview';
    }
  }

  void _changed(VoidCallback mutation) {
    if (!_sameAccount) {
      _notify('Akun berubah. Buka ulang Studio untuk melanjutkan.');
      return;
    }
    setState(() {
      mutation();
      _dirty = true;
      _generation++;
      _status = 'Perubahan belum disinkronkan';
    });
    _autosave?.cancel();
    _autosave = Timer(const Duration(milliseconds: 450), () async {
      try {
        await _store?.save(_doc, _revision);
        if (mounted && !_saving) {
          setState(
            () => _status = _store == null
                ? 'Perubahan belum disinkronkan'
                : 'Draf tersimpan di perangkat',
          );
        }
      } catch (_) {
        if (mounted) {
          setState(
            () => _status = 'Penyimpanan lokal gagal. Simpan ke server.',
          );
        }
      }
    });
  }

  void _phone(String key, dynamic value) =>
      _changed(() => _doc.setPhone(key, value));

  Future<void> _openAi({String? inlineTarget}) async {
    if (_loading || _saving || !_sameAccount) return;
    if ((_dirty || !_serverLoaded) && !await _save()) return;
    if (!mounted || _dirty || !_sameAccount) return;
    var generation = _generation;
    bool current() =>
        mounted && _sameAccount && !_dirty && generation == _generation;
    await AiStoryPartnerSheet.show(
      context,
      seriesId: widget.seriesId,
      episodeId: widget.episodeId,
      inlineTargetId: inlineTarget,
      isCanvasCurrent: current,
      onDraftChanged: (_) async {
        if (!current()) return false;
        final response = await _api.load(widget.episodeId);
        if (!current() || !response.success) return false;
        final data = modernMap(response.payload);
        if (data['document'] is! Map) return false;
        setState(() {
          _doc = ModernDocument(modernMap(data['document']));
          _savedSceneCount = _doc.scenes.length;
          _saveFailed = false;
          _serverLoaded = true;
          _revision = (data['revision'] as num?)?.toInt() ?? _revision;
          _publishedRevision =
              (data['published_revision'] as num?)?.toInt() ??
              _publishedRevision;
          _generation++;
          generation = _generation;
          _previewGeneration++;
          _status = 'Draf server setelah perubahan AI sudah dimuat';
        });
        try {
          await _store?.clear();
        } catch (_) {}
        return true;
      },
    );
  }

  Future<bool> _save() async {
    if (!_sameAccount) {
      _notify('Akun berubah. Draf tidak dikirim ke akun lain.');
      return false;
    }
    if (_saving) return false;
    _autosave?.cancel();
    final generation = _generation;
    final revision = _revision;
    final snapshot = _doc.copy();
    setState(() => _saving = true);
    var localSaved = false;
    try {
      try {
        if (_store != null) {
          await _store!.save(snapshot, revision);
          localSaved = true;
        }
      } catch (_) {
        // A device storage failure should not prevent saving to the server.
      }
      if (!mounted || !_sameAccount) return false;
      final response = await _api.save(
        widget.episodeId,
        snapshot.json,
        revision,
      );
      if (!mounted) return false;
      if (!response.success) {
        setState(() {
          _saveFailed = true;
          _status = modernAuthorError(response);
        });
        if (!localSaved && _store != null) {
          _notify(
            'Salinan di perangkat belum tersimpan. Biarkan Studio terbuka dan coba simpan lagi.',
          );
        }
        return false;
      }
      final data = modernMap(response.payload);
      setState(() {
        _serverLoaded = true;
        _saveFailed = false;
        _revision = (data['revision'] as num?)?.toInt() ?? _revision + 1;
        _publishedRevision =
            (data['published_revision'] as num?)?.toInt() ?? _publishedRevision;
        if (generation == _generation) {
          _dirty = false;
          if (data['document'] is Map) {
            _doc = ModernDocument(modernMap(data['document']));
          }
          _savedSceneCount = _doc.scenes.length;
        } else {
          _savedSceneCount = data['document'] is Map
              ? ModernDocument(modernMap(data['document'])).scenes.length
              : snapshot.scenes.length;
        }
        _status = _dirty
            ? 'Ada perubahan baru yang belum disinkronkan'
            : 'Tersimpan di server';
      });
      try {
        if (!_dirty) {
          await _store?.clear();
        } else {
          await _store?.save(_doc, _revision);
        }
      } catch (_) {
        if (mounted && _dirty) {
          _notify(
            'Perubahan terbaru belum tersimpan di perangkat. Simpan draf lagi.',
          );
        }
      }
      return true;
    } catch (_) {
      if (mounted) {
        setState(() {
          _saveFailed = true;
          _status = localSaved
              ? 'Sinkronisasi gagal. Salinan draf ada di perangkat. Coba lagi.'
              : 'Draf belum tersimpan. Periksa koneksi dan coba lagi.';
        });
      }
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _publish() async {
    if (_saving) return;
    final issues = _doc.validate(forPublish: true);
    if (issues.isNotEmpty) {
      setState(() => _status = 'Sebelum terbit: ${issues.first}');
      _tabs.animateTo(4);
      _notify(
        AppStrings.current.tr(
          'Some story parts still need attention. Tap Fix to continue.',
          'Masih ada bagian cerita yang perlu dilengkapi. Tekan Perbaiki untuk melanjutkan.',
        ),
      );
      return;
    }
    if (!await _save() || !mounted || !_sameAccount) return;
    if (_dirty || _doc.validate(forPublish: true).isNotEmpty) {
      _notify(
        AppStrings.current.tr(
          'Changes were made while saving. Save the latest draft before publishing.',
          'Ada perubahan saat menyimpan. Simpan perubahan terbaru sebelum menerbitkan.',
        ),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final res = await _api.publish(widget.episodeId, _revision);
      if (!mounted) return;
      if (res.success) {
        ApiService.invalidateCacheFor(
          ApiEndpoints.authorEpisodes(widget.seriesId),
        );
        setState(() {
          _publishedRevision = _revision;
          _status = AppStrings.current.tr(
            'Version $_revision published',
            'Versi $_revision diterbitkan',
          );
        });
        _notify(
          AppStrings.current.tr(
            'Episode published successfully.',
            'Episode berhasil diterbitkan.',
          ),
        );
      } else {
        final message = modernAuthorError(res, action: 'menerbitkan episode');
        setState(() => _status = message);
        _notify(message);
      }
    } catch (_) {
      _notify(
        AppStrings.current.tr(
          'Publish failed. Your draft is still safely saved.',
          'Penerbitan gagal. Draf tetap tersimpan.',
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _clone(String mode) async {
    if (_saving) return;
    final controller = TextEditingController(
      text: mode == 'continuation'
          ? '${widget.episodeTitle} - Lanjutan'
          : '${widget.episodeTitle} - Salinan',
    );
    final title = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          mode == 'continuation' ? 'Buat kelanjutan' : 'Duplikat episode',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              mode == 'continuation'
                  ? 'HP, karakter, dan isi aplikasi disalin. Alur episode baru dimulai kosong.'
                  : 'Seluruh isi disalin ke draf baru. Episode sumber tetap tersimpan.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              decoration: const InputDecoration(
                labelText: 'Judul episode baru',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Buat draf'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (title == null || title.isEmpty || !mounted) return;
    if (!await _save() || !mounted || _dirty) return;
    setState(() => _saving = true);
    try {
      final res = await _api.duplicate(widget.episodeId, mode, title);
      if (!mounted) return;
      if (!res.success) {
        _notify(res.message);
        return;
      }
      final payload = modernMap(res.payload);
      final id = (payload['episode_id'] as num?)?.toInt();
      if (id == null || id <= 0) {
        _notify(
          AppStrings.current.tr(
            'Draft created, but episode ID was missing. Refresh the episode list.',
            'Draf dibuat tetapi identitas episode belum diterima. Muat ulang daftar episode.',
          ),
        );
        return;
      }
      ApiService.invalidateCacheFor(
        ApiEndpoints.authorEpisodes(widget.seriesId),
      );
      final studio = modernMap(payload['studio']);
      final doc = modernMap(studio['document']);
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => ModernStudioScreen(
            seriesId:
                (payload['series_id'] as num?)?.toInt() ?? widget.seriesId,
            episodeId: id,
            episodeTitle: title,
            initialPhoneConfig: doc['phone'],
            initialAuScript: doc['script'],
            initialCharacters: modernMap(doc['phone'])['characters'],
            isAuthorPro: widget.isAuthorPro,
            api: widget.api,
            accountId: widget.accountId,
          ),
        ),
      );
    } catch (_) {
      _notify('Draf baru belum berhasil dibuat. Coba lagi.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _notify(String message) {
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  bool get _requiresAuthorPro => isAuthorProRestrictionMessage(_status);

  void _openAuthorPro() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AuthorProScreen()),
    );
  }

  PreferredSizeWidget _appBar(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final scaledLabel = MediaQuery.textScalerOf(context).scale(14);
    final compact = width < 400 || (width < 560 && scaledLabel > 20);
    return AppBar(
      leadingWidth: compact ? 48 : null,
      titleSpacing: compact ? 8 : null,
      title: compact
          ? Text(
              widget.episodeTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            )
          : Row(
              children: [
                const IosRealAppIcon(appKey: 'messages', size: 24),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.episodeTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
      actions: [
        IconButton(
          tooltip: AppStrings.current.tr('AI Story Partner', 'Teman AI'),
          onPressed: _loading || _saving ? null : _openAi,
          icon: const Icon(Icons.psychology_outlined),
        ),
        IconButton(
          tooltip: AppStrings.current.tr(
            'Test read',
            'Coba baca',
          ),
          onPressed: () => _tabs.animateTo(3),
          icon: const Icon(Icons.play_circle_outline),
        ),
        if (compact)
          IconButton(
            tooltip: _saving ? 'Menyimpan draf' : 'Simpan draf',
            onPressed: _saving ? null : _save,
            icon: const Icon(Icons.save_outlined),
          )
        else ...[
          TextButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Menyimpan...' : 'Simpan draf'),
          ),
          TextButton(
            onPressed: () => _tabs.animateTo(4),
            child: Text(_publishedRevision > 0 ? 'Perbarui' : 'Terbitkan'),
          ),
        ],
      ],
      bottom: TabBar(
        controller: _tabs,
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        tabs: [
          for (var i = 0; i < 5; i++)
            Tab(text: '${i + 1}. ${kModernStudioSteps[i]}'),
        ],
      ),
    );
  }

  Widget _draftStatus(BuildContext context) {
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final action = _requiresAuthorPro
        ? TextButton(
            onPressed: _openAuthorPro,
            child: const Text('Lihat paket Pro'),
          )
        : _dirty
        ? TextButton(
            onPressed: _saving ? null : _save,
            child: const Text('Sinkronkan lagi'),
          )
        : null;
    final compact =
        MediaQuery.sizeOf(context).width < 400 ||
        MediaQuery.textScalerOf(context).scale(14) > 20;
    final publishTag = _publishedRevision > 0
        ? 'Terbit (rev $_publishedRevision)'
        : 'Draf belum terbit';
    final sceneDeltaNote =
        _serverLoaded &&
            _saveFailed &&
            _dirty &&
            _savedSceneCount != _doc.scenes.length
        ? 'Di editor: ${_doc.scenes.length} adegan (lokal belum tersimpan) • Tersimpan di server: $_savedSceneCount adegan.'
        : null;
    final revisions = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Draf $_revision • $publishTag'),
        if (sceneDeltaNote != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              sceneDeltaNote,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
      ],
    );
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: keyboardOpen
          ? Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Tooltip(
                      message:
                          '$_status. Draf $_revision • Terbit $_publishedRevision',
                      child: Text(
                        _status,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  if (action != null)
                    IconButton(
                      tooltip: _requiresAuthorPro
                          ? 'Lihat paket Pro'
                          : 'Sinkronkan lagi',
                      onPressed: _requiresAuthorPro
                          ? _openAuthorPro
                          : (_saving ? null : _save),
                      icon: Icon(
                        _requiresAuthorPro
                            ? Icons.workspace_premium_outlined
                            : Icons.sync,
                      ),
                    ),
                ],
              ),
            )
          : ListTile(
              dense: true,
              title: Text(_status),
              subtitle: compact && action != null
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [revisions, action],
                    )
                  : revisions,
              trailing: compact ? null : action,
            ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: _appBar(context),
    body: Column(
      children: [
        if (_loading) const LinearProgressIndicator(),
        _draftStatus(context),
        if (_recovery != null)
          MaterialBanner(
            content: const Text('Draf lokal berbeda dari versi server.'),
            actions: [
              TextButton(
                onPressed: () {
                  _changed(() {
                    _doc = ModernDocument(modernMap(_recovery!['document']));
                    _revision =
                        (_recovery!['revision'] as num?)?.toInt() ?? _revision;
                    _recovery = null;
                  });
                },
                child: const Text('Pulihkan draf lokal'),
              ),
              TextButton(
                onPressed: () async {
                  await _store?.keepRecoveryCopy();
                  if (mounted) setState(() => _recovery = null);
                },
                child: const Text('Simpan salinan pemulihan'),
              ),
            ],
          ),
        Expanded(
          child: AnimatedBuilder(
            animation: _tabs,
            builder: (context, _) => switch (_tabs.index) {
              0 => _details(),
              1 => _characters(),
              2 => _writer(),
              3 => _preview(),
              _ => _publishing(),
            },
          ),
        ),
      ],
    ),
  );
  Widget _preview() {
    final errors = _doc.issues();
    if (errors.isNotEmpty) {
      return _page([
        const Text(
          'Periksa cerita sebelum mencoba',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        for (final error in errors) _issueTile(error),
        TextButton(
          onPressed: () => _tabs.animateTo(2),
          child: const Text('Kembali menulis'),
        ),
      ]);
    }
    return ModernPhonePlayer(
      key: ValueKey('preview_$_previewGeneration'),
      seriesId: widget.seriesId,
      episodeId: widget.episodeId,
      phoneConfig: _doc.phone,
      auScript: _doc.script,
      characters: _doc.cast,
      isTestRig: true,
      localPasscodeForTestRig: '${_doc.device['passcode'] ?? ''}',
      onBack: () => _tabs.animateTo(2),
    );
  }

  Widget _page(List<Widget> children) =>
      ListView(padding: const EdgeInsets.all(16), children: children);

  Widget _issueTile(ModernDocumentIssue issue) => ListTile(
    leading: const Icon(Icons.error_outline),
    title: Text(issue.message),
    trailing: TextButton(
      onPressed: () {
        setState(() {
          if (issue.step == 0 && issue.section != null) {
            _detail = issue.section!;
          }
          if (issue.step == 2) {
            _write = 'Adegan';
            _repairScene = issue.sceneId;
            _repairRequest++;
          }
        });
        _tabs.animateTo(issue.step);
      },
      child: const Text('Perbaiki'),
    ),
  );

  Widget _homeAppStatus(AuHomeScreen home) {
    final apps = <String>{
      for (final app in [...home.apps, ...home.dock, ...home.widgets])
        modernAppStatusKey(app, _doc.device),
    };
    const labels = {
      'active': 'Aktif',
      'hidden': 'Tersembunyi',
      'locked': 'Terkunci',
    };
    if (apps.isEmpty) return const SizedBox.shrink();
    return ExpansionTile(
      title: const Text('Akses aplikasi pembaca'),
      children: [
        for (final app in apps)
          ListTile(
            title: Text(modernAppNames[app] ?? app),
            trailing: DropdownButton<String>(
              value: modernAppStatus(_doc.phone, app),
              onChanged: (value) {
                if (value == null) return;
                _changed(() {
                  final next = modernUpdateAppStatus(_doc.phone, app, value);
                  _doc.setPhone('app_status', next['app_status']);
                  _doc.setPhone('device', next['device']);
                });
              },
              items: [
                for (final entry in labels.entries)
                  DropdownMenuItem(value: entry.key, child: Text(entry.value)),
              ],
            ),
          ),
      ],
    );
  }

  Widget _details() {
    final meta = modernMap(_doc.phone['meta']);
    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final label in ['Cerita', 'Perangkat', 'Layar utama'])
                Padding(
                  padding: const EdgeInsets.all(6),
                  child: ChoiceChip(
                    label: Text(label),
                    selected: _detail == label,
                    onSelected: (_) => setState(() => _detail = label),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: switch (_detail) {
            'Perangkat' => AuDeviceEditor(
              device: AuDevice.fromJson(_doc.device),
              onChanged: (value) {
                final old = AuDevice.fromJson(_doc.device).toJson();
                final next = value.toJson();
                final raw = {..._doc.device};
                for (final key in {...old.keys, ...next.keys}) {
                  if (jsonEncode(old[key]) != jsonEncode(next[key])) {
                    if (next.containsKey(key)) {
                      raw[key] = next[key];
                    } else {
                      raw.remove(key);
                    }
                  }
                }
                _phone('device', raw);
              },
            ),
            'Layar utama' => _homeEditor(),
            _ => _page([
              EpisodeMusicPicker(episodeId: widget.episodeId),
              for (final entry in {
                'title': 'Judul cerita',
                'city': 'Kota / latar',
                'district': 'Wilayah',
                'description': 'Deskripsi',
              }.entries)
                ModernField(
                  label: entry.value,
                  value: meta[entry.key],
                  lines: entry.key == 'description' ? 4 : 1,
                  onChanged: (v) => _phone('meta', {...meta, entry.key: v}),
                ),
              ModernField(
                label: 'Pemilik HP (ID karakter)',
                value: _doc.device['owner'],
                onChanged: (v) =>
                    _phone('device', {..._doc.device, 'owner': v}),
              ),
              ModernField(
                label: 'Wallpaper URL',
                value: modernList(_doc.device['wallpapers']).firstOrNull,
                onChanged: (v) => _phone('device', {
                  ..._doc.device,
                  'wallpapers': [
                    v,
                    ...modernList(_doc.device['wallpapers']).skip(1),
                  ],
                }),
              ),
              ModernContentEditor(
                name: 'Wallpaper',
                value: modernList(_doc.device['wallpapers']),
                onChanged: (v) =>
                    _phone('device', {..._doc.device, 'wallpapers': v}),
              ),
              ModernField(
                label: 'Aplikasi chat utama',
                value: _doc.device['chat_app'] ?? 'whatsapp',
                onChanged: (v) =>
                    _phone('device', {..._doc.device, 'chat_app': v}),
              ),
              ModernField(
                label: 'Aplikasi chat kedua (opsional)',
                value: _doc.device['secondary_chat_app'],
                onChanged: (v) =>
                    _phone('device', {..._doc.device, 'secondary_chat_app': v}),
              ),
              SwitchListTile(
                title: const Text('Nama karakter dapat diisi pembaca'),
                value: _doc.device['allow_reader_name'] == true,
                onChanged: (v) =>
                    _phone('device', {..._doc.device, 'allow_reader_name': v}),
              ),
              ModernContentEditor(
                name: 'unread',
                value: modernMap(_doc.device['unread']),
                onChanged: (v) =>
                    _phone('device', {..._doc.device, 'unread': v}),
              ),
              ExpansionTile(
                title: const Text('Cerita dari situs lain'),
                children: [
                  const Text(
                    'Untuk cerita di situs lain, buat episode tautan eksternal. Sumber diperiksa sebelum terbit. URL media di adegan hanya menjadi isi cerita; draf Studio ini tetap tersimpan.',
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.link),
                    label: const Text('Buat episode tautan eksternal'),
                    onPressed: _saving
                        ? null
                        : () async {
                            await _save();
                            if (!mounted || _dirty || _saving) return;
                            await Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => ModernExternalEpisodeScreen(
                                  seriesId: widget.seriesId,
                                ),
                              ),
                            );
                          },
                  ),
                ],
              ),
            ]),
          },
        ),
      ],
    );
  }

  Widget _homeEditor() {
    final home = AuHomeScreen.fromJson(modernMap(_doc.device['home_screen']));
    return Column(
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 200),
          child: SingleChildScrollView(child: _homeAppStatus(home)),
        ),
        Expanded(
          child: AuHomeScreenEditor(
            homeScreen: home,
            appCatalog: modernAppNames,
            onChanged: (v) => _phone('device', {
              ..._doc.device,
              'home_screen': {
                ...modernMap(_doc.device['home_screen']),
                'apps': v.apps,
                'dock': v.dock,
                'hidden': v.hidden,
                'widgets': v.widgets,
              },
            }),
          ),
        ),
      ],
    );
  }

  Future<void> _openUnifiedCastImport() async {
    final s = context.strings;
    final currentCast = _doc.cast;
    final saveableCast = currentCast
        .map(
          (c) => <String, dynamic>{
            'char_key': (c['id'] ?? '').toString().trim(),
            'display_name': (c['name'] ?? 'Karakter').toString().trim(),
            'avatar_url': (c['avatar'] ?? '').toString().trim(),
            'role_tag': (c['role'] ?? 'person').toString().trim(),
            'is_protagonist': c['role'] == 'owner',
          },
        )
        .where((c) => (c['char_key'] as String).isNotEmpty)
        .toList();

    final result = await UnifiedCastImportSheet.show(
      context,
      seriesId: widget.seriesId,
      targetMode: 'modern',
      isObsidianDark: false,
      existingModernCharacters: currentCast,
      currentCastToSave: saveableCast,
    );
    if (result == null || !mounted) return;
    final merged = mergeModernCharactersNonDestructive(
      _doc.cast,
      result.characters,
    );
    _setCast(merged);
    _notify(
      s.tr(
        '${result.importedCount} character(s) added, ${result.skippedCount} existing skipped.',
        '${result.importedCount} tokoh ditambahkan, ${result.skippedCount} sudah ada dilewati.',
      ),
    );
  }

  Widget _characters() {
    final s = context.strings;
    final cast = _doc.cast;
    return _page([
      const Text(
        'ID karakter tetap dipakai oleh adegan, kontak, dan grup. Nama dapat diubah tanpa memutus alur.',
      ),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        key: const Key('modern_import_unified_cast_btn'),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(double.infinity, 48),
        ),
        onPressed: _openUnifiedCastImport,
        icon: const Icon(Icons.group_add_rounded, size: 18),
        label: Text(
          s.tr(
            'Import Cast from Universe / Series',
            'Ambil Tokoh dari Universe / Seri Lain',
          ),
        ),
      ),
      const SizedBox(height: 12),
      for (var i = 0; i < cast.length; i++)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: ModernContentEditor(
              key: ValueKey(cast[i]['id'] ?? i),
              name: 'Karakter ${i + 1}',
              value: cast[i],
              onChanged: (v) {
                final next = [...cast];
                next[i] = modernMap(v);
                _setCast(next);
              },
            ),
          ),
        ),
      FilledButton.icon(
        style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
        onPressed: () => _setCast([
          ...cast,
          {
            'id': modernId('cast'),
            'name': 'Karakter ${cast.length + 1}',
            'avatar': '',
            'bio': '',
            'role': cast.isEmpty ? 'owner' : 'person',
          },
        ]),
        icon: const Icon(Icons.person_add_outlined),
        label: const Text('Tambah karakter'),
      ),
    ]);
  }

  void _setCast(List<Map<String, dynamic>> cast) {
    final raw = {...modernMap(_doc.phone['characters'])};
    final owner = cast.where((c) => c['role'] == 'owner').lastOrNull;
    final companion = cast.where((c) => c['role'] == 'companion').lastOrNull;
    if (owner != null) {
      raw['owner'] = owner;
    } else {
      raw.remove('owner');
    }
    if (companion != null) {
      raw['companion'] = companion;
    } else {
      raw.remove('companion');
    }
    raw['people'] = [
      for (final person in cast)
        if (person['id'] != owner?['id'] && person['id'] != companion?['id'])
          {
            ...person,
            if (['owner', 'companion'].contains(person['role']))
              'role': 'person',
          },
    ];
    raw['display'] = {
      ...modernMap(raw['display']),
      for (final c in cast) '${c['id']}': c['name'],
    };
    _changed(() {
      _doc.setPhone('characters', raw);
      if (owner != null) {
        _doc.setPhone('device', {..._doc.device, 'owner': owner['id']});
      }
    });
  }

  Widget _writer() => _page([
    LayoutBuilder(
      builder: (context, constraints) {
        final seg = SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'Adegan', label: Text('Adegan')),
            ButtonSegment(value: 'Aplikasi', label: Text('Aplikasi HP')),
          ],
          selected: {_write},
          onSelectionChanged: (v) => setState(() => _write = v.first),
        );
        if (constraints.maxWidth < 360 ||
            MediaQuery.textScalerOf(context).scale(14) > 20) {
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: seg,
          );
        }
        return seg;
      },
    ),
    const SizedBox(height: 16),
    if (_write == 'Adegan') ...[
      if (_doc.flow.isEmpty &&
          modernList(_doc.script['checkpoints']).isNotEmpty)
        ExpansionTile(
          title: const Text('Checkpoint lama'),
          subtitle: const Text(
            'Isi lama tetap tersimpan. Ubah secara terstruktur atau tambah alur baru.',
          ),
          children: [
            ModernContentEditor(
              name: 'checkpoints',
              value: _doc.script['checkpoints'],
              onChanged: (v) =>
                  _changed(() => _doc.setScript('checkpoints', v)),
            ),
          ],
        ),
      ModernFlowComposer(
        key: ValueKey(_repairRequest),
        initialSceneId: _repairScene,
        flow: _doc.flow,
        cast: _doc.cast,
        onAiAssist: (id) => _openAi(inlineTarget: id),
        onChanged: (v) => _changed(() => _doc.setScript('flow', v)),
      ),
    ] else ...[
      const Text(
        'Isi aplikasi adalah arsip yang bisa dijelajahi pembaca. Dialog kejadian utama ditulis di Adegan.',
      ),
      const SizedBox(height: 12),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final key in const [
              'whatsapp',
              'instagram',
              'x',
              'messages',
              'notes',
              'photos',
              'mail',
              'music',
              'phone',
            ]) ...[
              IosRealAppIcon(appKey: key, size: 30),
              const SizedBox(width: 8),
            ],
          ],
        ),
      ),
      const SizedBox(height: 12),
      for (final app in modernAppNames.entries)
        ExpansionTile(
          key: ValueKey('app_${app.key}'),
          leading: IosRealAppIcon(appKey: app.key, size: 30),
          title: Text(app.value),
          children: [
            ModernContentEditor(
              name: app.key,
              value:
                  _doc.apps[app.key] ??
                  (['notes', 'mail'].contains(app.key)
                      ? <dynamic>[]
                      : modernAppSeed(app.key)),
              onChanged: (v) => _phone('apps', {..._doc.apps, app.key: v}),
            ),
          ],
        ),
    ],
  ]);
  Widget _publishing() {
    final errors = _doc.issues(forPublish: true);
    return _page([
      Row(
        children: [
          const IosRealAppIcon(appKey: 'messages', size: 28),
          const SizedBox(width: 8),
          const IosRealAppIcon(appKey: 'notes', size: 28),
          const SizedBox(width: 8),
          const IosRealAppIcon(appKey: 'instagram', size: 28),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Draf dan versi terbit',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      const Text(
        'Simpan draf menyimpan perubahan episode ini. Pembaca menerima versi yang dipilih saat Terbitkan atau Perbarui versi terbit.',
      ),
      const SizedBox(height: 12),
      Text(
        '${_publishedRevision > 0 ? 'Status: Terbit (rev $_publishedRevision)' : 'Status: Draf (belum terbit)'} • ${_doc.scenes.length} adegan • ${_doc.cast.length} karakter • ${_doc.apps.length} aplikasi',
      ),
      for (final error in errors) _issueTile(error),
      const SizedBox(height: 16),
      OutlinedButton.icon(
        onPressed: () => _tabs.animateTo(3),
        icon: const Icon(Icons.play_circle_outline),
        label: const Text('Coba baca'),
      ),
      const SizedBox(height: 12),
      FilledButton.icon(
        onPressed: _saving || errors.isNotEmpty ? null : _publish,
        icon: const Icon(Icons.publish),
        label: Text(
          _publishedRevision > 0 ? 'Perbarui versi terbit' : 'Terbitkan',
        ),
      ),
      const SizedBox(height: 20),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          OutlinedButton.icon(
            onPressed: _saving ? null : () => _clone('duplicate'),
            icon: const Icon(Icons.copy),
            label: const Text('Duplikat episode'),
          ),
          OutlinedButton.icon(
            onPressed: _saving ? null : () => _clone('continuation'),
            icon: const Icon(Icons.add_box_outlined),
            label: const Text('Buat kelanjutan'),
          ),
        ],
      ),
      if (_status.contains('perangkat lain')) ...[
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: () async {
            await _store?.keepRecoveryCopy();
            if (!mounted) return;
            setState(() => _loading = true);
            await _load();
          },
          child: const Text('Simpan salinan lokal lalu muat server'),
        ),
      ],
    ]);
  }
}
