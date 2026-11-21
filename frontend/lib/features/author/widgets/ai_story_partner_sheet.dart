import 'dart:async';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/services/auth_provider.dart';
import '../../../core/services/api_service.dart';
import '../ai/ai_studio_client.dart';
import '../ai/ai_studio_models.dart';
import '../screens/author_pro_screen.dart';

/// The sheet only reviews and requests server-authorized changes. It never
/// merges a model response into the live editor or publishes an episode.
class AiStoryPartnerSheet extends StatefulWidget {
  const AiStoryPartnerSheet({
    super.key,
    required this.seriesId,
    this.episodeId,
    this.initialTab = 0,
    this.inlineTargetId,
    this.api,
    this.accountId,
    this.isCanvasCurrent,
    this.onDraftChanged,
    this.sourceOnly = false,
    this.onOpenStudio,
    this.pollInterval = const Duration(seconds: 2),
  });
  final int seriesId;
  final int? episodeId;
  final int initialTab;
  final String? inlineTargetId, accountId;
  final AiStudioApi? api;
  final bool Function()? isCanvasCurrent;
  final Future<bool> Function(AiStudioState state)? onDraftChanged;
  final bool sourceOnly;
  final VoidCallback? onOpenStudio;
  final Duration pollInterval;

  static Future<void> show(
    BuildContext context, {
    required int seriesId,
    int? episodeId,
    int initialTab = 0,
    String? inlineTargetId,
    bool Function()? isCanvasCurrent,
    Future<bool> Function(AiStudioState)? onDraftChanged,
    bool sourceOnly = false,
    VoidCallback? onOpenStudio,
  }) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 900),
    builder: (context) => SizedBox(
      height: MediaQuery.sizeOf(context).height * .94,
      child: AiStoryPartnerSheet(
        seriesId: seriesId,
        episodeId: episodeId,
        initialTab: initialTab,
        inlineTargetId: inlineTargetId,
        isCanvasCurrent: isCanvasCurrent,
        onDraftChanged: onDraftChanged,
        sourceOnly: sourceOnly,
        onOpenStudio: onOpenStudio,
      ),
    ),
  );

  @override
  State<AiStoryPartnerSheet> createState() => _AiStoryPartnerSheetState();
}

class _AiStoryPartnerSheetState extends State<AiStoryPartnerSheet>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  late final AiStudioApi _api;
  final _message = TextEditingController(),
      _recap = TextEditingController(),
      _tail = TextEditingController();
  final _bible = <String, TextEditingController>{
    for (final key in _bibleLabels.keys) key: TextEditingController(),
  };
  static const _bibleLabels = {
    'premise': 'Premis cerita',
    'tone': 'Nada dan gaya bahasa',
    'world_rules': 'Aturan dunia cerita',
    'pinned_notes': 'Catatan paten author',
    'character_notes': 'Sifat dan gaya bicara karakter',
    'open_threads': 'Konflik yang belum selesai',
  };
  List<String> _memoryProposalLines(Map<String, dynamic> proposal) {
    final notes = aiMap(proposal['story_bible']);
    final fields = notes.isEmpty ? proposal : notes;
    return [
      for (final entry in _bibleLabels.entries)
        if (fields[entry.key] is String &&
            '${fields[entry.key]}'.trim().isNotEmpty)
          '${entry.value}: ${fields[entry.key]}',
      if (proposal['summary'] is String &&
          '${proposal['summary']}'.trim().isNotEmpty)
        'Ringkasan usulan: ${proposal['summary']}',
    ];
  }

  AiStudioState? _state;
  Map<String, dynamic> _memory = {}, _blueprint = {}, _digest = {};
  AiStudioJob? _job;
  AiPendingJobStore? _jobStore;
  Timer? _pollTimer;
  DateTime? _pollStarted;
  int _epoch = 0,
      _pollEpoch = 0,
      _memoryEditRevision = 0,
      _blueprintEditRevision = 0;
  int? _recapSource;
  String? _account;
  String _error = '', _notice = '', _mode = 'append', _anchor = '';
  bool _loading = true, _busy = false, _uploading = false, _expired = false;
  bool _memoryDirty = false, _blueprintDirty = false, _usable = false;
  bool _recapDirty = false;
  bool _uncertainRequest = false;
  String? _pendingAction;
  Map<String, dynamic>? _pendingBody;
  final _attachments = <String>[];
  final _attachmentExpirations = <String, DateTime>{};
  final _uploadRequests = AiAttachmentRequestIds();
  bool get _working =>
      _busy ||
      _uploading ||
      _uncertainRequest ||
      (_job != null && !_job!.terminal);
  bool get _current => !_expired && (_account == _currentAccount());
  bool get _canvasCurrent => widget.isCanvasCurrent?.call() ?? true;
  bool get _keyboardOpen => MediaQuery.viewInsetsOf(context).bottom > 0;
  bool get _isModern => aiMap(_state?.json['series'])['au_type'] == 'modern';
  bool get _canGenerate =>
      !widget.sourceOnly &&
      _usable &&
      _current &&
      !_working &&
      _state?.canGenerate == true;
  bool get _canDigest =>
      _usable && _current && !_working && _state?.canDigest == true;
  bool get _canContinue => _canGenerate && _state?.needsRecap != true;
  String _currentAccount() {
    if (widget.accountId != null) return widget.accountId!;
    try {
      return context.read<AuthProvider>().user?['id']?.toString() ?? 'guest';
    } catch (_) {
      return 'preview';
    }
  }

  @override
  void initState() {
    super.initState();
    _api = widget.api ?? LiveAiStudioApi();
    _tabs = TabController(
      length: widget.sourceOnly ? 2 : 3,
      initialIndex: widget.sourceOnly
          ? (widget.initialTab == 2 ? 1 : 0)
          : widget.initialTab.clamp(0, 2),
      vsync: this,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.accountId == null) {
      try {
        context.watch<AuthProvider>();
      } catch (_) {}
    }
    final account = _currentAccount();
    if (_account == null) {
      _account = account;
      if (widget.episodeId != null) {
        _jobStore = AiPendingJobStore(
          account,
          widget.seriesId,
          widget.episodeId!,
        );
      }
      unawaited(_load());
    } else if (_account != account) {
      _epoch++;
      _pollEpoch++;
      _pollTimer?.cancel();
      _expired = true;
      _usable = false;
      _loading = _busy = _uploading = false;
      _state = null;
      _job = null;
      _memory = {};
      _blueprint = {};
      _digest = {};
      _clearPendingRequest();
      _attachments.clear();
      _attachmentExpirations.clear();
      _uploadRequests.clear();
      _message.clear();
      _recap.clear();
      _tail.clear();
      for (final controller in _bible.values) {
        controller.clear();
      }
      _error =
          'Akun berubah. Tutup panel ini dan buka lagi dari akun yang aktif.';
    }
  }

  @override
  void dispose() {
    _epoch++;
    _pollEpoch++;
    _pollTimer?.cancel();
    _tabs.dispose();
    _message.dispose();
    _recap.dispose();
    _tail.dispose();
    for (final controller in _bible.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _install(AiStudioState state) {
    _state = state;
    _memory = state.memory;
    if (!_blueprintDirty) {
      _blueprint = aiCopy(state.blueprint);
      _blueprintEditRevision = state.sessionRevision;
    }
    _installMemory(state.memory);
    final proposal = state.proposal;
    if (['', 'append', 'replace_empty'].contains(proposal['insert_mode'])) {
      _mode = proposal['insert_mode'] == ''
          ? 'append'
          : '${proposal['insert_mode']}';
      final anchor = '${proposal['anchor_scene_id'] ?? ''}';
      final encodedAnchor = Uri.encodeComponent(anchor);
      _anchor = anchor.isEmpty
          ? ''
          : proposal['anchor_choice_index'] is num
          ? '$encodedAnchor|choice:${proposal['anchor_choice_index']}'
          : '$encodedAnchor|next';
    }
    _recapSource ??=
        widget.sourceOnly || state.currentSource['needs_recap'] == true
        ? widget.episodeId
        : aiInt(state.context['previous_episode_id']) > 0
        ? aiInt(state.context['previous_episode_id'])
        : widget.episodeId;
    if (!_recapDirty && _digest.isEmpty) _prefillRecap();
  }

  void _prefillRecap() {
    final source =
        _sources
            .where((s) => aiInt(s['episode_id']) == _recapSource)
            .firstOrNull ??
        <String, dynamic>{};
    _recap.text = '${source['summary'] ?? ''}';
    _tail.text = '${source['tail_text'] ?? ''}';
  }

  void _installMemory(Map<String, dynamic> memory) {
    _memory = memory;
    if (_memoryDirty) return;
    _memoryEditRevision = aiInt(memory['revision']);
    final bible = aiMap(memory['story_bible']);
    for (final key in _bible.keys) {
      _bible[key]!.text = '${bible[key] ?? ''}';
    }
  }

  Future<void> _load({bool resume = true}) async {
    final epoch = ++_epoch;
    if (mounted) {
      setState(() {
        _loading = true;
        _usable = false;
        _error = '';
      });
    }
    try {
      final response = widget.episodeId == null
          ? await _api.memory(widget.seriesId)
          : await _api.state(widget.episodeId!);
      if (!mounted || epoch != _epoch || !_current) return;
      if (!response.success) throw StateError(aiFailureMessage(response));
      setState(() {
        if (widget.episodeId == null) {
          final data = aiMap(response.payload);
          _installMemory(aiMap(data['memory'] ?? data));
        } else {
          _install(
            AiStudioState.fromJson(
              response.payload,
              seriesId: widget.seriesId,
              episodeId: widget.episodeId!,
            ),
          );
        }
        _usable = true;
        _loading = false;
      });
      if (resume && widget.episodeId != null) {
        final pending = await _jobStore?.load();
        if (!mounted || epoch != _epoch || !_current) return;
        final active = aiMap(_state?.session['active_job']);
        final id = '${active['id'] ?? pending?['job_id'] ?? ''}';
        if (id.isNotEmpty) {
          _clearPendingRequest();
          setState(
            () => _job = AiStudioJob.fromJson(
              active.isEmpty ? {'id': id, 'status': 'running'} : active,
            ),
          );
          _watchJob(id);
        } else if (pending != null &&
            '${pending['request_id'] ?? ''}'.isNotEmpty) {
          setState(() => _uncertainRequest = true);
          final response = await _api.jobByRequest(
            widget.episodeId!,
            '${pending['request_id']}',
          );
          if (!mounted || epoch != _epoch || !_current) return;
          final job = AiStudioJob.fromJson(aiMap(response.payload)['job']);
          if (response.success && job.id.isNotEmpty) {
            await _jobStore?.save(
              requestId: '${pending['request_id']}',
              action: '${pending['action']}',
              jobId: job.id,
            );
            if (!mounted || epoch != _epoch || !_current) return;
            setState(() {
              _clearPendingRequest();
              _job = job;
            });
            _watchJob(job.id);
          } else if (response.statusCode == 404 && _pendingBody == null) {
            await _jobStore?.clear();
            if (!mounted || epoch != _epoch || !_current) return;
            setState(() {
              _clearPendingRequest();
              _notice =
                  'Permintaan sebelumnya belum ditemukan. Periksa hasil di panel ini sebelum mengirim permintaan baru.';
            });
          } else {
            setState(
              () => _error = response.statusCode == 404
                  ? 'Permintaan belum ditemukan. Anda dapat mengirim ulang permintaan yang sama.'
                  : 'Status permintaan belum dapat diperiksa. Periksa lagi sebelum membuat permintaan baru.',
            );
          }
        }
      }
    } catch (error) {
      if (mounted && epoch == _epoch && _current) {
        setState(() {
          _usable = false;
          _loading = false;
          _error = error is StateError
              ? error.message.toString()
              : 'Konteks AI belum dapat dimuat. Periksa koneksi lalu coba lagi.';
        });
      }
    }
  }

  Future<void> _run(
    Future<ApiResponse> Function() action, {
    bool reload = true,
  }) async {
    if (_working || !_current || !_usable) return;
    setState(() {
      _busy = true;
      _error = '';
      _notice = '';
    });
    try {
      final result = await action();
      if (!mounted || !_current) return;
      if (!result.success) {
        setState(() => _error = aiFailureMessage(result));
        return;
      }
      if (reload) await _load(resume: false);
    } catch (_) {
      if (mounted && _current) {
        setState(
          () => _error =
              'Permintaan belum berhasil. Periksa koneksi lalu coba lagi.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _start(String action, Map<String, dynamic> extra) async {
    if (!(action == 'digest' ? _canDigest : _canGenerate) ||
        widget.episodeId == null) {
      return;
    }
    if (action == 'digest' && _pruneExpiredAttachments()) {
      setState(
        () => _error =
            'Screenshot privat sudah kedaluwarsa. Unggah ulang gambar yang ingin dipelajari.',
      );
      return;
    }
    if ((action == 'prepare' ||
            action == 'inline-assist' ||
            extra['intent'] == 'blueprint') &&
        _state?.needsRecap == true) {
      setState(
        () => _error =
            'Lengkapi atau konfirmasi ringkasan sumber cerita terlebih dahulu agar alurnya tetap nyambung.',
      );
      return;
    }
    final prompt = '${extra['message'] ?? extra['instruction'] ?? ''}';
    final maxPromptChars = _state!.maxPromptChars;
    if (prompt.runes.length > maxPromptChars) {
      setState(
        () => _error =
            'Instruksi maksimal $maxPromptChars karakter. Ringkas instruksi lalu coba lagi.',
      );
      return;
    }
    if (!_canvasCurrent) {
      setState(
        () => _error =
            'Draf berubah. Tutup panel, simpan draf terbaru, lalu buka kembali.',
      );
      return;
    }
    _pendingAction = action;
    _pendingBody = aiCopy({
      ..._state!.guards,
      'request_id': aiRequestId(),
      ...extra,
    });
    await _sendPendingRequest();
  }

  void _clearPendingRequest() {
    _uncertainRequest = false;
    _pendingAction = null;
    _pendingBody = null;
  }

  Future<void> _sendPendingRequest() async {
    if (_busy ||
        !_current ||
        widget.episodeId == null ||
        _pendingBody == null ||
        _pendingAction == null) {
      return;
    }
    final body = aiCopy(_pendingBody!);
    final action = _pendingAction!;
    final request = '${body['request_id']}';
    setState(() {
      _busy = true;
      _uncertainRequest = true;
      _error = '';
      _notice = '';
    });
    try {
      await _jobStore?.save(requestId: request, action: action);
      if (!mounted || !_current) return;
      final response = await _api.start(widget.episodeId!, action, body);
      if (!mounted || !_current) return;
      if (!response.success) {
        final message = aiFailureMessage(response);
        if (aiMap(response.payload)['code'] == 'attachment_expired') {
          _attachments.clear();
          _attachmentExpirations.clear();
          _uploadRequests.clear();
        }
        final rejectedBeforeJob = const [
          'provider_unconfigured',
          'provider_unavailable',
          'feature_disabled',
        ].contains(aiMap(response.payload)['code']);
        if (rejectedBeforeJob ||
            (response.statusCode != null &&
                response.statusCode! >= 400 &&
                response.statusCode! < 500)) {
          await _jobStore?.clear();
          if (!mounted || !_current) return;
          _clearPendingRequest();
        }
        await _load();
        if (mounted &&
            _current &&
            (_job == null || _job!.terminal) &&
            !_uncertainRequest) {
          setState(() => _error = message);
        }
        return;
      }
      final job = AiStudioJob.fromJson(aiMap(response.payload)['job']);
      if (job.id.isEmpty) {
        setState(
          () => _error =
              'Identitas pekerjaan belum diterima. Muat ulang konteks sebelum mencoba lagi.',
        );
        return;
      }
      await _jobStore?.save(requestId: request, action: action, jobId: job.id);
      if (!mounted || !_current) return;
      setState(() {
        _clearPendingRequest();
        _job = job;
        _message.clear();
      });
      _watchJob(job.id);
    } catch (_) {
      if (mounted && _current) {
        await _load();
        if (!mounted || !_current || !_uncertainRequest) return;
        setState(
          () => _error =
              'Permintaan belum terkonfirmasi. Muat ulang untuk memeriksa pekerjaan yang sudah diterima server.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _watchJob(String id) {
    _pollTimer?.cancel();
    final epoch = ++_pollEpoch;
    _pollStarted = DateTime.now();
    unawaited(_poll(id, epoch));
  }

  Future<void> _poll(String id, int epoch) async {
    if (!mounted ||
        !_current ||
        epoch != _pollEpoch ||
        widget.episodeId == null) {
      return;
    }
    try {
      final response = await _api.job(widget.episodeId!, id);
      if (!mounted || !_current || epoch != _pollEpoch) return;
      if (!response.success) {
        setState(() => _error = aiFailureMessage(response));
        if ([401, 403, 404, 409].contains(response.statusCode)) {
          _job = null;
          await _jobStore?.clear();
          return;
        }
      } else {
        final job = AiStudioJob.fromJson(aiMap(response.payload)['job']);
        setState(() => _job = job);
        if (job.terminal) {
          await _jobStore?.clear();
          if (!mounted || !_current || epoch != _pollEpoch) return;
          if (job.succeeded && job.result.containsKey('source_hash')) {
            _digest = job.result;
            _recapSource = aiInt(_digest['source_episode_id']);
            _recap.text = '${_digest['summary'] ?? ''}';
            _tail.text = '${_digest['tail_text'] ?? ''}';
          }
          final error = job.succeeded
              ? ''
              : aiFailureMessage(
                  ApiResponse(
                    success: false,
                    message: '${job.json['message'] ?? ''}',
                    data: {'code': job.json['error_code']},
                  ),
                );
          await _load(resume: false);
          if (mounted && _current) {
            setState(() {
              if (_usable) _error = error;
              _notice = job.succeeded && _usable
                  ? 'Hasil sudah siap. Periksa sebelum menyetujui atau menerapkan.'
                  : '';
            });
          }
          return;
        }
      }
    } catch (_) {
      if (mounted && _current && epoch == _pollEpoch) {
        setState(
          () => _error =
              'Status pekerjaan belum dapat diperiksa. Karya belum diubah.',
        );
      }
    }
    if (!mounted || !_current || epoch != _pollEpoch) return;
    if (DateTime.now().difference(_pollStarted!) > const Duration(minutes: 2)) {
      setState(
        () => _notice =
            'Pekerjaan masih berjalan. Anda dapat menutup panel dan memeriksanya lagi nanti.',
      );
      return;
    }
    _pollTimer = Timer(widget.pollInterval, () => unawaited(_poll(id, epoch)));
  }

  Future<void> _cancelJob() async {
    final job = _job;
    if (job == null || widget.episodeId == null || !_current) return;
    final response = await _api.cancel(widget.episodeId!, job.id);
    if (!mounted || !_current) return;
    if (!response.success) {
      setState(() => _error = aiFailureMessage(response));
      return;
    }
    _pollEpoch++;
    _pollTimer?.cancel();
    await _jobStore?.clear();
    if (!mounted || !_current) return;
    setState(() => _job = null);
    await _load(resume: false);
  }

  Future<void> _saveBlueprint(bool approved) async {
    if (widget.episodeId == null) return;
    await _run(() async {
      final result = await _api.blueprint(widget.episodeId!, {
        'expected_session_revision': _blueprintEditRevision,
        'blueprint': {...aiCopy(_blueprint), 'approved': approved},
      });
      if (result.success && mounted && _current) _blueprintDirty = false;
      return result;
    });
  }

  Map<String, dynamic> get _insert => {
    'insert_mode': _mode,
    if (_mode == 'append' && _anchor.isNotEmpty)
      'anchor_scene_id': Uri.decodeComponent(_anchor.split('|').first),
    if (_mode == 'append' && _anchor.contains('|choice:'))
      'anchor_choice_index': int.parse(_anchor.split('|choice:').last),
  };
  bool get _proposalInline =>
      '${_state?.proposal['target_id'] ?? ''}'.isNotEmpty;
  Map<String, dynamic> get _preparedInsert {
    final proposal = _state?.proposal ?? <String, dynamic>{};
    return {
      'insert_mode': proposal['insert_mode'] == ''
          ? 'append'
          : proposal['insert_mode'],
      if ('${proposal['anchor_scene_id'] ?? ''}'.isNotEmpty)
        'anchor_scene_id': proposal['anchor_scene_id'],
      if (proposal['anchor_choice_index'] is num)
        'anchor_choice_index': proposal['anchor_choice_index'],
    };
  }

  bool get _preparedTargetMatches {
    final proposal = _state?.proposal ?? <String, dynamic>{};
    if (_proposalInline) {
      return widget.inlineTargetId == null ||
          widget.inlineTargetId == proposal['target_id'];
    }
    if (!proposal.containsKey('insert_mode')) return true;
    final mode = proposal['insert_mode'] == ''
        ? 'append'
        : proposal['insert_mode'];
    return mode == _mode &&
        '${proposal['anchor_scene_id'] ?? ''}' ==
            '${_insert['anchor_scene_id'] ?? ''}' &&
        proposal['anchor_choice_index'] == _insert['anchor_choice_index'];
  }

  Future<void> _apply({bool undo = false}) async {
    if (!undo && _blueprintDirty && !_proposalInline) {
      setState(
        () => _error =
            'Blueprint berubah. Simpan dan setujui, lalu siapkan proposal baru sebelum menerapkan.',
      );
      return;
    }
    if (_state == null ||
        widget.episodeId == null ||
        !_canvasCurrent ||
        (!undo && !_preparedTargetMatches)) {
      setState(
        () => _error =
            'Draf lokal berubah. Tutup panel dan simpan perubahan sebelum melanjutkan.',
      );
      return;
    }
    final state = _state!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(undo ? 'Batalkan hasil AI terakhir?' : 'Terapkan ke draf?'),
        content: Text(
          undo
              ? 'Hanya diizinkan jika draf belum diedit atau dirender sejak hasil AI diterapkan. Undo AI tidak mengubah gambar slide yang sudah dirender.'
              : 'Perubahan akan disimpan sebagai draf di server. Periksa hasil setelah diterapkan; episode tidak diterbitkan otomatis.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Kembali'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(undo ? 'Batalkan hasil' : 'Terapkan draf'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || !_current || !_canvasCurrent) return;
    await _run(() async {
      final response = undo
          ? await _api.undo(widget.episodeId!, {
              'request_id': aiRequestId(),
              'undo_id': aiMap(state.session['last_apply'])['id'],
              'expected_canvas_fingerprint': state.fingerprint,
            })
          : await _api.apply(widget.episodeId!, {
              ...state.guards,
              'request_id': aiRequestId(),
              'proposal_id': state.proposal['id'],
              ...(_proposalInline ? _preparedInsert : _insert),
            });
      if (!mounted || !_current || !response.success) return response;
      final next = AiStudioState.fromJson(
        aiMap(response.payload)['state'],
        seriesId: widget.seriesId,
        episodeId: widget.episodeId!,
      );
      final adopted =
          _canvasCurrent && (await widget.onDraftChanged?.call(next) ?? true);
      if (mounted && _current) {
        setState(
          () => _notice = adopted
              ? (undo
                    ? 'Perubahan AI dibatalkan di draf.'
                    : aiMap(next.json['series'])['au_type'] == 'classic'
                    ? 'Draf diperbarui. Tinjau lalu render slide baru sebelum menerbitkan. Render atau edit baru akan menutup Undo AI.'
                    : 'Draf Modern diperbarui. Tinjau sebagai pembaca sebelum menerbitkan.')
              : 'Server menyimpan draf baru. Edit lokal Anda dipertahankan; buka ulang Studio untuk memeriksa versi server.',
        );
      }
      return response;
    });
  }

  List<Map<String, dynamic>> get _sources {
    final byId = <int, Map<String, dynamic>>{};
    for (final raw in [
      ...aiList(_memory['episodes']),
      ...aiList(_state?.context['missing_episodes']),
      if (_state?.currentSource.isNotEmpty == true) _state!.currentSource,
    ]) {
      final source = aiMap(raw), id = aiInt(aiMap(raw)['episode_id']);
      if (id > 0) byId[id] = {...?byId[id], ...source};
    }
    if (widget.episodeId != null) {
      byId[widget.episodeId!] = {
        'episode_id': widget.episodeId,
        'title': 'Episode ini',
        'source_hash':
            _state?.canvas['source_hash'] ?? _state?.fingerprint ?? '',
        ...?byId[widget.episodeId!],
      };
    }
    return byId.values.toList();
  }

  bool _pruneExpiredAttachments() {
    final expired = _attachmentExpirations.entries
        .where((entry) => !entry.value.isAfter(DateTime.now()))
        .map((entry) => entry.key)
        .toSet();
    _attachments.removeWhere(expired.contains);
    for (final id in expired) {
      _attachmentExpirations.remove(id);
    }
    return expired.isNotEmpty;
  }

  Future<void> _upload() async {
    if (_working || widget.episodeId == null || !_current) return;
    setState(() {
      _uploading = true;
      _error = '';
      _pruneExpiredAttachments();
    });
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['png', 'jpg', 'jpeg', 'webp'],
        allowMultiple: true,
      );
      if (!mounted || !_current || picked == null) return;
      final remaining = 5 - _attachments.length;
      if (picked.files.length > remaining ||
          picked.files.any((f) => f.size > 5242880 || f.path == null)) {
        setState(
          () => _error =
              'Pilih maksimal $remaining gambar lagi, masing-masing maksimal 5 MB.',
        );
        return;
      }
      for (final file in picked.files) {
        final selected = File(file.path!);
        final requestId = await _uploadRequests.forFile(selected);
        if (!mounted || !_current) return;
        final response = await _api.attachment(
          widget.episodeId!,
          selected,
          requestId,
        );
        if (!mounted || !_current) return;
        if (!response.success) {
          if (aiMap(response.payload)['code'] == 'attachment_expired') {
            _uploadRequests.clear();
          }
          setState(() => _error = aiFailureMessage(response));
          break;
        }
        final attachment = aiMap(aiMap(response.payload)['attachment']);
        final id = '${attachment['id'] ?? ''}';
        if (id.isEmpty) {
          setState(
            () => _error =
                'Lampiran privat belum terkonfirmasi. Coba unggah ulang.',
          );
          break;
        }
        final expires = DateTime.tryParse('${attachment['expires_at'] ?? ''}');
        _uploadRequests.rememberExpiry(requestId, expires);
        if (expires != null) _attachmentExpirations[id] = expires;
        if (!_attachments.contains(id)) setState(() => _attachments.add(id));
      }
    } catch (_) {
      if (mounted && _current) {
        setState(
          () => _error =
              'Screenshot belum berhasil diunggah secara privat. Coba lagi.',
        );
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: Column(
      children: [
        ListTile(
          dense: _keyboardOpen,
          title: Text(
            widget.sourceOnly ? 'Ringkasan & ingatan AI' : 'Teman Diskusi AI',
          ),
          subtitle: _keyboardOpen
              ? null
              : Text(
                  widget.sourceOnly
                      ? 'Pelajari sumber, periksa, lalu simpan ringkasannya'
                      : 'Diskusikan, tinjau blueprint, lalu terapkan ke draf',
                ),
          trailing: IconButton(
            tooltip: 'Tutup panel AI',
            onPressed: () => Navigator.maybePop(context),
            icon: const Icon(Icons.close),
          ),
        ),
        TabBar(
          controller: _tabs,
          tabs: [
            Tab(text: widget.sourceOnly ? 'Ringkasan' : 'Diskusi'),
            if (!widget.sourceOnly) const Tab(text: 'Blueprint'),
            const Tab(text: 'Ingatan'),
          ],
        ),
        if (_loading) const LinearProgressIndicator(),
        if (!_keyboardOpen && _error.isNotEmpty) _banner(_error, error: true),
        if (!_keyboardOpen && _notice.isNotEmpty) _banner(_notice),
        if (_job != null && !_job!.terminal && _keyboardOpen)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                const Expanded(child: Text('AI sedang memproses...')),
                IconButton(
                  tooltip: 'Periksa status',
                  onPressed: () => _watchJob(_job!.id),
                  icon: const Icon(Icons.refresh),
                ),
                TextButton(
                  onPressed: _cancelJob,
                  child: const Text('Batalkan'),
                ),
              ],
            ),
          ),
        if (_job != null && !_job!.terminal && !_keyboardOpen)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                const Text(
                  'Pekerjaan AI berjalan. Aman ditutup dan dibuka lagi.',
                ),
                TextButton(
                  onPressed: () => _watchJob(_job!.id),
                  child: const Text('Periksa status'),
                ),
                TextButton(
                  onPressed: _cancelJob,
                  child: const Text('Batalkan pekerjaan'),
                ),
              ],
            ),
          ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [
              _discussion(),
              if (!widget.sourceOnly) _blueprintTab(),
              _memoryTab(),
            ],
          ),
        ),
      ],
    ),
  );
  Widget _banner(String text, {bool error = false}) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(12),
    color: error
        ? Theme.of(context).colorScheme.errorContainer
        : Theme.of(context).colorScheme.surfaceContainerHigh,
    child: Row(
      children: [
        Expanded(child: Text(text)),
        if (!_working && !_expired)
          IconButton(
            tooltip: 'Muat ulang konteks AI',
            onPressed: _load,
            icon: const Icon(Icons.refresh),
          ),
      ],
    ),
  );
  Widget _page(List<Widget> children) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      if (_keyboardOpen && _error.isNotEmpty) _banner(_error, error: true),
      if (_keyboardOpen && _notice.isNotEmpty) _banner(_notice),
      if (_uncertainRequest && !_busy) ...[
        const Text(
          'Periksa status permintaan sebelumnya agar tidak membuat pekerjaan ganda.',
        ),
        OutlinedButton(
          onPressed: _load,
          child: const Text('Periksa permintaan sebelumnya'),
        ),
        if (_pendingBody != null)
          FilledButton(
            onPressed: _sendPendingRequest,
            child: const Text('Kirim ulang permintaan yang sama'),
          ),
      ],
      for (final child in children)
        Padding(padding: const EdgeInsets.only(bottom: 12), child: child),
    ],
  );
  Widget _field(
    String label,
    String value,
    ValueChanged<String> changed, {
    int maxLines = 3,
    int maxLength = 1600,
    String? fieldKey,
  }) => TextFormField(
    key: ValueKey(fieldKey ?? '$label:$_blueprintEditRevision'),
    initialValue: value,
    enabled: !_working && _current && _usable,
    maxLines: maxLines,
    maxLength: maxLength,
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
    ),
    onChanged: changed,
  );
  Widget _discussion() {
    final state = _state;
    if (widget.episodeId == null) {
      return _page([
        const Text(
          'Buka Teman Diskusi AI dari episode untuk menyusun kelanjutannya. Ingatan seri dapat diedit di tab Ingatan.',
        ),
      ]);
    }
    if (state == null) {
      return _page([
        const Text('Konteks seri belum tersedia.'),
        OutlinedButton(onPressed: _load, child: const Text('Coba muat lagi')),
      ]);
    }
    if (widget.sourceOnly) {
      return _page([
        const Text(
          'Pelajari sumber dan konfirmasikan ringkasannya agar ingatan seri tetap nyambung.',
        ),
        Text(
          widget.onOpenStudio == null
              ? 'Episode tautan tetap memakai sumber aslinya. Buat episode Native Modern Studio untuk melanjutkan cerita dengan AI.'
              : 'Halaman foto tetap tersimpan. Konfirmasikan ringkasannya di sini, lalu lanjutkan cerita di Studio Classic.',
        ),
        _bridge(),
        if (widget.onOpenStudio != null)
          OutlinedButton(
            onPressed: !_working && _current
                ? () {
                    Navigator.pop(context);
                    widget.onOpenStudio!();
                  }
                : null,
            child: const Text('Lanjutkan di Studio Classic'),
          ),
      ]);
    }
    final result = _job?.result ?? <String, dynamic>{};
    return _page([
      if (!state.canGenerate)
        Text(
          '${state.capabilities['reason'] ?? ''}'.trim().isEmpty
              ? 'Layanan AI belum dikonfigurasi atau sedang tidak tersedia. Ingatan seri dan ringkasan manual tetap dapat digunakan.'
              : '${state.capabilities['reason']}',
        ),
      Text(
        'Sisa hari ini: diskusi ${state.remaining('chat')} • penerapan ${state.remaining('apply')} • digest ${state.remaining('digest')}',
      ),
      TextButton(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => const AuthorProScreen()),
        ),
        child: const Text('Lihat paket Author Pro'),
      ),
      if ('${state.context['greeting'] ?? ''}'.isNotEmpty)
        Text('${state.context['greeting']}'),
      if ('${state.context['previous_summary'] ?? ''}'.isNotEmpty)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              'Sambungan episode sebelumnya\n${state.context['previous_summary']}\n${state.previousTail}',
            ),
          ),
        ),
      for (final warning in aiList(state.context['warnings']))
        Text('Perlu diperiksa: $warning'),
      if (state.needsRecap)
        const Text(
          'Lengkapi atau konfirmasi ringkasan sumber cerita sebelum menyusun blueprint atau melanjutkan kanvas. Diskusi tetap dapat digunakan.',
        ),
      for (final warning in aiList(
        aiMap(result['context_coverage'])['warnings'],
      ))
        Text('Cakupan konteks AI: $warning'),
      ExpansionTile(
        initiallyExpanded: state.needsRecap || _digest.isNotEmpty,
        title: const Text('Pelajari episode foto atau tautan'),
        subtitle: const Text(
          'Ringkasan manual, screenshot privat, atau pindai sumber',
        ),
        children: [_bridge()],
      ),
      for (final message in aiList(state.session['messages']))
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              '${aiMap(message)['role'] == 'user' ? 'Anda' : 'AI'}\n${aiMap(message)['content'] ?? ''}',
            ),
          ),
        ),
      if ('${result['reply_text'] ?? ''}'.isNotEmpty &&
          aiList(state.session['messages']).isEmpty)
        Text('${result['reply_text']}'),
      if (aiList(result['clarifying_questions']).isNotEmpty) ...[
        const Text('Yang perlu Anda konfirmasi sebelum cerita dilanjutkan:'),
        for (final question in aiList(result['clarifying_questions']))
          SelectableText('• $question'),
      ],
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final chip in aiList(result['quick_chips']))
            ActionChip(
              label: Text('$chip'),
              onPressed: _canGenerate
                  ? () {
                      _message.text = '$chip';
                    }
                  : null,
            ),
        ],
      ),
      TextField(
        controller: _message,
        maxLines: 3,
        maxLength: state.maxPromptChars,
        enabled: !_working && _current,
        decoration: InputDecoration(
          labelText: widget.inlineTargetId == null
              ? 'Ide, pertanyaan, atau arah cerita'
              : 'Instruksi untuk bagian terpilih',
          border: const OutlineInputBorder(),
        ),
      ),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          FilledButton.icon(
            onPressed:
                (widget.inlineTargetId == null ? _canGenerate : _canContinue)
                ? () {
                    if (_message.text.trim().isEmpty) return;
                    unawaited(
                      _start(
                        widget.inlineTargetId == null
                            ? 'chat'
                            : 'inline-assist',
                        widget.inlineTargetId == null
                            ? {'message': _message.text.trim()}
                            : {
                                'instruction': _message.text.trim(),
                                'target_id': widget.inlineTargetId,
                                'insert_mode': 'append',
                              },
                      ),
                    );
                  }
                : null,
            icon: const Icon(Icons.send),
            label: Text(
              widget.inlineTargetId == null
                  ? 'Kirim diskusi'
                  : 'Poles bagian terpilih',
            ),
          ),
          OutlinedButton(
            onPressed: _canContinue
                ? () => _start('chat', {
                    'message': _message.text.trim().isEmpty
                        ? 'Susun blueprint dari diskusi dan konteks yang sudah dikonfirmasi.'
                        : _message.text.trim(),
                    'intent': 'blueprint',
                  })
                : null,
            child: const Text('Susun blueprint'),
          ),
        ],
      ),
      if (aiMap(result['memory_proposal']).isNotEmpty) ...[
        const Text(
          'AI mengusulkan pembaruan ingatan. Periksa dan salin hanya fakta yang Anda setujui ke tab Ingatan; catatan paten tidak diubah otomatis.',
        ),
        for (final line in _memoryProposalLines(
          aiMap(result['memory_proposal']),
        ))
          SelectableText(line),
      ],
    ]);
  }

  Widget _bridge() {
    final sources = _sources;
    final source =
        sources
            .where((s) => aiInt(s['episode_id']) == _recapSource)
            .firstOrNull ??
        <String, dynamic>{};
    final hash = aiInt(_digest['source_episode_id']) == _recapSource
        ? '${_digest['source_hash'] ?? source['source_hash'] ?? ''}'
        : '${source['source_hash'] ?? ''}';
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (sources.isNotEmpty)
            DropdownButtonFormField<int>(
              isExpanded: true,
              initialValue:
                  sources.any((s) => aiInt(s['episode_id']) == _recapSource)
                  ? _recapSource
                  : null,
              decoration: const InputDecoration(labelText: 'Episode sumber'),
              items: [
                for (final s in sources)
                  DropdownMenuItem(
                    value: aiInt(s['episode_id']),
                    child: Text(
                      '${s['title'] ?? 'Episode ${s['episode_number'] ?? ''}'}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: _working
                  ? null
                  : (id) => setState(() {
                      _recapSource = id;
                      _digest = {};
                      _attachments.clear();
                      _attachmentExpirations.clear();
                      _recapDirty = false;
                      _prefillRecap();
                    }),
            ),
          const SizedBox(height: 8),
          const Text(
            'Tulisan kecil bisa salah terbaca. Hasil sampel gambar adalah sebagian konteks, bukan seluruh episode. Periksa sebelum mengonfirmasi.',
          ),
          if (_digest.isNotEmpty)
            Text(
              'Kualitas ekstraksi: ${_digest['quality'] ?? 'partial'} • Belum dikonfirmasi',
            ),
          if (aiList(_digest['detected_characters']).isNotEmpty)
            Text(
              'Tokoh yang terdeteksi: ${aiList(_digest['detected_characters']).join(', ')}. Periksa lalu tambahkan melalui editor Karakter bila diperlukan; Cast tidak diubah otomatis.',
            ),
          const Text(
            'Saat memilih Pindai, screenshot diproses penyedia AI yang dikonfigurasi. Hindari data pribadi dan kredensial nyata.',
          ),
          TextField(
            controller: _recap,
            onChanged: (_) => _recapDirty = true,
            enabled: !_working && _current,
            maxLines: 4,
            maxLength: 1600,
            decoration: const InputDecoration(
              labelText: 'Apa yang terjadi? Tokoh, hubungan, dan konflik',
            ),
          ),
          TextField(
            controller: _tail,
            onChanged: (_) => _recapDirty = true,
            enabled: !_working && _current,
            maxLines: 2,
            maxLength: 2400,
            decoration: const InputDecoration(
              labelText: 'Berhenti pada dialog atau cliffhanger apa?',
            ),
          ),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: !_working && _current && _attachments.length < 5
                    ? _upload
                    : null,
                icon: const Icon(Icons.lock_outline),
                label: const Text('Screenshot privat (maks. 5)'),
              ),
              TextButton(
                onPressed: _canDigest && _recapSource != null
                    ? () => _start('digest', {
                        'source_episode_id': _recapSource,
                        'attachment_ids': List<String>.from(_attachments),
                      })
                    : null,
                child: const Text('Pindai sumber / screenshot'),
              ),
            ],
          ),
          Wrap(
            spacing: 6,
            children: [
              for (var i = 0; i < _attachments.length; i++)
                InputChip(
                  label: Text('Screenshot ${i + 1} privat'),
                  onDeleted: _working
                      ? null
                      : () => setState(() {
                          _attachmentExpirations.remove(
                            _attachments.removeAt(i),
                          );
                        }),
                ),
            ],
          ),
          FilledButton(
            onPressed:
                !_working &&
                    _current &&
                    _usable &&
                    hash.isNotEmpty &&
                    _recapSource != null
                ? () {
                    if (_recap.text.trim().isEmpty) {
                      setState(
                        () => _error = 'Tulis atau periksa ringkasan dahulu.',
                      );
                      return;
                    }
                    unawaited(
                      _run(() async {
                        final result = await _api.recap(widget.episodeId!, {
                          'source_episode_id': _recapSource,
                          'expected_source_hash': hash,
                          'summary': _recap.text.trim(),
                          'tail_text': _tail.text.trim(),
                          'confirmed': true,
                          'quality': 'manual',
                          'attachment_ids': List<String>.from(_attachments),
                        });
                        if (result.success && mounted && _current) {
                          setState(() {
                            _attachments.clear();
                            _attachmentExpirations.clear();
                            _digest = {};
                            _recapDirty = false;
                          });
                        }
                        return result;
                      }),
                    );
                  }
                : null,
            child: const Text('Saya sudah periksa, simpan ringkasan'),
          ),
          if (hash.isEmpty)
            const Text(
              'Hash sumber belum tersedia. Muat ulang konteks sebelum menyimpan ringkasan.',
            ),
        ],
      ),
    );
  }

  Widget _blueprintTab() {
    if (widget.episodeId == null) {
      return _page([const Text('Pilih episode untuk mengedit blueprint.')]);
    }
    final state = _state;
    final beats = aiList(_blueprint['beats']);
    final anchors = _isModern ? aiList(state?.canvas['anchors']) : <dynamic>[];
    final choices = <DropdownMenuItem<String>>[
      const DropdownMenuItem(value: '', child: Text('Pilih titik sambung')),
      for (final raw in anchors) ...[
        if (aiList(aiMap(raw)['choices']).isEmpty)
          DropdownMenuItem(
            value: '${Uri.encodeComponent('${aiMap(raw)['id']}')}|next',
            child: Text(
              '${aiMap(raw)['title'] ?? aiMap(raw)['id']} → berikutnya',
              overflow: TextOverflow.ellipsis,
            ),
          ),
        for (final rawChoice in aiList(aiMap(raw)['choices']))
          DropdownMenuItem(
            value:
                '${Uri.encodeComponent('${aiMap(raw)['id']}')}|choice:${aiMap(rawChoice)['index']}',
            child: Text(
              '${aiMap(raw)['title'] ?? aiMap(raw)['id']} → ${aiMap(rawChoice)['label']}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
    ];
    return _page([
      const Text(
        'Tinjau urutan dalam bahasa cerita. Setiap perubahan membatalkan persetujuan blueprint sebelumnya.',
      ),
      _field(
        'Judul blueprint',
        '${_blueprint['title'] ?? ''}',
        (v) => setState(() {
          _blueprint = {..._blueprint, 'title': v, 'approved': false};
          _blueprintDirty = true;
        }),
        maxLength: 120,
      ),
      _field(
        'Ringkasan arah episode',
        '${_blueprint['summary'] ?? ''}',
        (v) => setState(() {
          _blueprint = {..._blueprint, 'summary': v, 'approved': false};
          _blueprintDirty = true;
        }),
      ),
      for (var i = 0; i < beats.length; i++)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(child: Text('Bagian ${i + 1}')),
                    IconButton(
                      tooltip: 'Naikkan beat',
                      onPressed: _working || i == 0
                          ? null
                          : () => setState(() {
                              _blueprint = aiMoveBeat(_blueprint, i, i - 1);
                              _blueprintDirty = true;
                            }),
                      icon: const Icon(Icons.arrow_upward),
                    ),
                    IconButton(
                      tooltip: 'Turunkan beat',
                      onPressed: _working || i == beats.length - 1
                          ? null
                          : () => setState(() {
                              _blueprint = aiMoveBeat(_blueprint, i, i + 1);
                              _blueprintDirty = true;
                            }),
                      icon: const Icon(Icons.arrow_downward),
                    ),
                    IconButton(
                      tooltip: 'Hapus beat',
                      onPressed: _working
                          ? null
                          : () => setState(() {
                              final next = aiList(_blueprint['beats'])
                                ..removeAt(i);
                              _blueprint = {
                                ..._blueprint,
                                'beats': next,
                                'approved': false,
                              };
                              _blueprintDirty = true;
                            }),
                      icon: const Icon(Icons.delete_outline),
                    ),
                  ],
                ),
                _field(
                  'Judul bagian ${i + 1}',
                  '${aiMap(beats[i])['title'] ?? ''}',
                  (v) => setState(() {
                    _blueprint = aiUpdateBeat(_blueprint, i, {'title': v});
                    _blueprintDirty = true;
                  }),
                  fieldKey: '${aiMap(beats[i])['id']}:title',
                  maxLength: 120,
                ),
                const SizedBox(height: 8),
                _field(
                  'Isi bagian ${i + 1}',
                  '${aiMap(beats[i])['description'] ?? ''}',
                  (v) => setState(() {
                    _blueprint = aiUpdateBeat(_blueprint, i, {
                      'description': v,
                    });
                    _blueprintDirty = true;
                  }),
                  fieldKey: '${aiMap(beats[i])['id']}:description',
                ),
                if ('${aiMap(beats[i])['type'] ?? ''}'.isNotEmpty)
                  Text('Bentuk bagian: ${aiMap(beats[i])['type']}'),
                if (aiList(aiMap(beats[i])['character_keys']).isNotEmpty)
                  Text(
                    'Karakter: ${aiList(aiMap(beats[i])['character_keys']).join(', ')}',
                  ),
              ],
            ),
          ),
        ),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          OutlinedButton(
            onPressed: _working || !_usable || beats.length >= 12
                ? null
                : () => setState(() {
                    _blueprint = {
                      ..._blueprint,
                      'approved': false,
                      'beats': [
                        ...beats,
                        {
                          'id': aiRequestId(),
                          'title': '',
                          'description': '',
                          'type': 'narasi',
                          'character_keys': <String>[],
                        },
                      ],
                    };
                    _blueprintDirty = true;
                  }),
            child: const Text('Tambah bagian'),
          ),
          OutlinedButton(
            onPressed: !_working && _usable
                ? () => _saveBlueprint(false)
                : null,
            child: const Text('Simpan blueprint'),
          ),
          FilledButton(
            onPressed: !_working && _usable && beats.isNotEmpty
                ? () => _saveBlueprint(true)
                : null,
            child: const Text('Setujui blueprint'),
          ),
        ],
      ),
      Text(
        _blueprint['approved'] == true && !_blueprintDirty
            ? 'Blueprint ini sudah disetujui.'
            : 'Blueprint belum disetujui atau memiliki perubahan.',
      ),
      SegmentedButton<String>(
        segments: [
          const ButtonSegment(value: 'append', label: Text('Tambahkan')),
          ButtonSegment(
            value: 'replace_empty',
            label: const Text('Isi draf kosong'),
            enabled: state?.canvas['is_empty'] == true,
          ),
        ],
        selected: {_mode},
        onSelectionChanged: _working
            ? null
            : (s) => setState(() => _mode = s.first),
      ),
      if (!_isModern)
        const Text(
          'Slide baru akan ditambahkan setelah slide terakhir. Slide yang sudah ada tetap dipertahankan.',
        ),
      if (anchors.isNotEmpty && _mode == 'append')
        DropdownButtonFormField<String>(
          key: ValueKey('anchor:$_anchor'),
          initialValue: choices.any((item) => item.value == _anchor)
              ? _anchor
              : '',
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Titik sambung Modern'),
          items: choices,
          onChanged: _working ? null : (v) => setState(() => _anchor = v ?? ''),
        ),
      FilledButton.icon(
        onPressed:
            _canContinue &&
                state?.canApply == true &&
                (_mode != 'replace_empty' ||
                    state?.canvas['is_empty'] == true) &&
                _blueprint['approved'] == true &&
                !_blueprintDirty &&
                (anchors.isEmpty || _mode != 'append' || _anchor.isNotEmpty)
            ? () => _start('prepare', _insert)
            : null,
        icon: const Icon(Icons.auto_awesome),
        label: const Text('Siapkan proposal kanvas'),
      ),
      if (state?.needsRecap == true)
        TextButton(
          onPressed: () => _tabs.animateTo(0),
          child: const Text('Lengkapi ringkasan sumber'),
        ),
      if (state?.proposal.isNotEmpty == true) ...[
        Text(
          '${state!.proposal['summary'] ?? 'Proposal kanvas siap diperiksa'}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        for (final line in aiPreviewLines(state.proposal['content']))
          Text(line),
        if (_proposalInline)
          const Text(
            'Usulan ini mengganti satu bagian cerita yang dipilih saat permintaan dibuat. Mode penambahan di atas hanya digunakan untuk menyiapkan usulan kanvas baru.',
          ),
        const Text(
          'Hasil ini belum mengubah kanvas. Tombol berikut menyimpan perubahan sebagai draf, bukan menerbitkannya.',
        ),
        FilledButton(
          onPressed:
              !_working &&
                  _usable &&
                  _current &&
                  (!_blueprintDirty || _proposalInline) &&
                  state.canApply &&
                  state.session['stage'] != 'applied' &&
                  _preparedTargetMatches &&
                  _canvasCurrent
              ? _apply
              : null,
          child: const Text('Tinjau dan terapkan ke draf'),
        ),
        if (state.session['stage'] == 'applied')
          const Text(
            'Proposal ini sudah diterapkan. Buat proposal baru untuk perubahan berikutnya.',
          ),
        if (!_preparedTargetMatches)
          Text(
            _proposalInline
                ? 'Usulan ini dibuat untuk bagian lain. Buka bagian semula atau siapkan usulan baru untuk bagian yang sedang dipilih.'
                : 'Titik sambung atau mode berubah. Siapkan proposal baru untuk pilihan ini.',
          ),
        if (_blueprintDirty && !_proposalInline)
          const Text(
            'Blueprint berubah. Simpan dan setujui, lalu siapkan proposal baru sebelum menerapkan.',
          ),
      ],
      if (aiMap(state?.session['last_apply'])['can_undo'] == true)
        OutlinedButton.icon(
          onPressed: !_working && _current && _canvasCurrent
              ? () => _apply(undo: true)
              : null,
          icon: const Icon(Icons.undo),
          label: const Text('Batalkan penerapan AI terakhir'),
        ),
    ]);
  }

  Widget _memoryTab() => _page([
    const Text(
      'Ingatan hanya untuk seri ini. Catatan paten dan koreksi author tidak diubah otomatis oleh AI.',
    ),
    for (final key in _bible.keys)
      TextField(
        controller: _bible[key],
        enabled: !_working && _current,
        maxLines: key == 'premise' ? 2 : 3,
        maxLength: 4000,
        decoration: InputDecoration(
          labelText: _bibleLabels[key],
          border: const OutlineInputBorder(),
        ),
        onChanged: (_) => _memoryDirty = true,
      ),
    FilledButton.icon(
      onPressed: !_working && _current && _usable
          ? () => _run(() async {
              final response = await _api.saveMemory(widget.seriesId, {
                'expected_memory_revision': _memoryEditRevision,
                'story_bible': {
                  for (final key in _bible.keys) key: _bible[key]!.text.trim(),
                },
              });
              if (response.success && mounted && _current) _memoryDirty = false;
              return response;
            })
          : null,
      icon: const Icon(Icons.save_outlined),
      label: const Text('Simpan ingatan seri'),
    ),
    for (final raw in aiList(_memory['episodes']))
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(
          '${aiMap(raw)['episode_number'] ?? ''}. ${aiMap(raw)['title'] ?? 'Episode'}',
        ),
        subtitle: Text(
          '${aiMap(raw)['summary'] ?? ''}\nKualitas: ${aiMap(raw)['quality'] ?? 'belum dipelajari'} • ${aiMap(raw)['stale'] == true
              ? 'Sumber berubah'
              : aiMap(raw)['confirmed'] == true
              ? 'Dikonfirmasi author'
              : 'Perlu konfirmasi'}',
        ),
      ),
  ]);
}
