import 'dart:async';
import 'dart:convert';
import '../widgets/episode_music_picker.dart';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/services/auth_provider.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/image_service.dart';
import '../../../core/utils/user_message.dart';
import '../studio/classic_capture_engine.dart';
import '../studio/classic_fase3_editor_panel.dart';
import '../studio/classic_fase4_editor_panel.dart';
import '../studio/classic_fase6_editor_panel.dart';
import '../studio/classic_fase6_logic.dart';
import '../studio/classic_local_draft.dart';
import '../widgets/ai_story_partner_sheet.dart';
import '../studio/classic_panel_tokens.dart';
import '../studio/classic_post_editor_panel.dart';
import '../studio/classic_qc_carousel_sheet.dart';
import '../studio/classic_slide_canvas.dart';
import '../studio/classic_studio_logic.dart';
import '../studio/classic_studio_sheets.dart';
import '../studio/classic_studio_theme.dart';
import '../studio/classic_message_editor.dart';

class ClassicStudioScreen extends StatelessWidget {
  final int seriesId;
  final int episodeId;
  final String episodeTitle;
  final dynamic initialAuScript;
  final dynamic initialCharacters;
  final ClassicLocalDraft? playgroundDraft;

  const ClassicStudioScreen({
    super.key,
    required this.seriesId,
    required this.episodeId,
    required this.episodeTitle,
    this.initialAuScript,
    this.initialCharacters,
    this.playgroundDraft,
  });

  @override
  Widget build(BuildContext context) =>
      ClassicStudioTheme(child: _ClassicStudioContent(this));
}

class _ClassicStudioContent extends StatefulWidget {
  const _ClassicStudioContent(this.screen);

  final ClassicStudioScreen screen;
  int get seriesId => screen.seriesId;
  int get episodeId => screen.episodeId;
  String get episodeTitle => screen.episodeTitle;
  dynamic get initialAuScript => screen.initialAuScript;
  dynamic get initialCharacters => screen.initialCharacters;
  ClassicLocalDraft? get playgroundDraft => screen.playgroundDraft;

  @override
  State<_ClassicStudioContent> createState() => _ClassicStudioScreenState();
}

class _ClassicStudioScreenState extends State<_ClassicStudioContent> {
  static const List<Map<String, String>> _chatSkins = [
    {'id': 'imessage_glass', 'label': 'iMessage Glass'},
    {'id': 'imessage', 'label': 'iMessage Classic'},
    {'id': 'whatsapp', 'label': 'WhatsApp iOS'},
    {'id': 'ig_dm', 'label': 'Instagram DM'},
    {'id': 'line', 'label': 'LINE'},
    {'id': 'telegram', 'label': 'Telegram'},
    {'id': 'messenger', 'label': 'Messenger'},
    {'id': 'discord', 'label': 'Discord Channel'},
    {'id': 'kakao', 'label': 'KakaoTalk'},
    {'id': 'tiktok_dm', 'label': 'TikTok DM'},
  ];

  final ClassicCaptureEngine _captureEngine = ClassicCaptureEngine();
  final TextEditingController _msgCtrl = TextEditingController();
  final TextEditingController _watermarkCtrl = TextEditingController(
    text: ClassicPanelTokens.defaultWatermark,
  );

  List<ClassicCastMember> _cast = [];
  ClassicUndoStack<List<Map<String, dynamic>>> _history = ClassicUndoStack(
    const [],
    maxSteps: 25,
  );

  int _selectedIdx = 0;
  String _aspectRatio = '4:5';
  String _activeSpeakerKey = 'me';
  String _msgKind = 'text';
  String _bubbleColor = 'auto';
  final List<String> _composerPhotos = [];
  bool _uploadingComposerPhoto = false;
  bool _loading = true;
  bool _saving = false;
  bool _isPreviewMode = false;
  String? _renderProgress;
  Set<String> _knownServerUids = {};
  Map<String, String> _panelErrors = {};
  Map<String, dynamic> _classicSettings = const {};
  List<Map<String, dynamic>> _panelTemplates = const [];
  bool _exportingZip = false;
  String? _draftAccount;
  int _editGeneration = 0;
  String? _aiSyncedSignature;
  Map<String, dynamic>? _recoveryDraft;
  bool _recoveryPending = false;
  ClassicLocalDraft? _importedPlayground;
  final TextEditingController _groupNameCtrl = TextEditingController();
  final TextEditingController _sbTimeCtrl = TextEditingController(
    text: '21:15',
  );
  final TextEditingController _sbCarrierCtrl = TextEditingController();
  final TextEditingController _sbBatteryCtrl = TextEditingController(
    text: '78',
  );

  List<Map<String, dynamic>> get _panels => _history.present;

  Map<String, dynamic>? get _selectedPanel =>
      _panels.isNotEmpty && _selectedIdx < _panels.length
      ? _panels[_selectedIdx]
      : null;

  @override
  void initState() {
    super.initState();
    _hydrateInitialSync();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        _draftAccount = context.read<AuthProvider>().user?['id']?.toString();
      } catch (_) {}
      unawaited(_loadStudio());
    });
  }

  void _hydrateInitialSync() {
    if (widget.initialCharacters != null) {
      try {
        final rawChars = widget.initialCharacters is String
            ? jsonDecode(widget.initialCharacters as String)
            : widget.initialCharacters;
        if (rawChars is List) {
          _cast = rawChars
              .whereType<Map>()
              .map((e) => ClassicCastMember.fromJson(e.cast<String, dynamic>()))
              .toList();
          if (_cast.isNotEmpty) _activeSpeakerKey = _cast.first.charKey;
        }
      } catch (_) {}
    }

    final migrated = _tryMigrateLegacyScript(widget.initialAuScript);
    if (migrated.isNotEmpty) {
      _history = ClassicUndoStack(migrated, maxSteps: 25);
      _loading = false;
    }
  }

  @override
  void dispose() {
    _msgCtrl.dispose();
    _watermarkCtrl.dispose();
    _groupNameCtrl.dispose();
    _sbTimeCtrl.dispose();
    _sbCarrierCtrl.dispose();
    _sbBatteryCtrl.dispose();
    super.dispose();
  }

  String get _episodeDraftKey =>
      'altverse_classic_studio_draft_${Uri.encodeComponent(_draftAccount ?? 'preview')}_ep_${widget.episodeId}_v3';

  void _syncInspectorControllersFromPanel(Map<String, dynamic>? panel) {
    final doc =
        (panel?['doc_json'] as Map?)?.cast<String, dynamic>() ?? const {};
    final groupName = (doc['groupName'] ?? '').toString();
    if (_groupNameCtrl.text != groupName) _groupNameCtrl.text = groupName;
    final sb =
        (doc['statusBar'] as Map?)?.cast<String, dynamic>() ??
        ClassicStudioLogic.statusBarPresets['malam_2115']!;
    final sbTime = (sb['time'] ?? '21:15').toString();
    final sbCarrier = (sb['carrier'] ?? '').toString();
    final sbBattery = ((sb['battery'] as num?)?.toInt() ?? 80).toString();
    if (_sbTimeCtrl.text != sbTime) _sbTimeCtrl.text = sbTime;
    if (_sbCarrierCtrl.text != sbCarrier) _sbCarrierCtrl.text = sbCarrier;
    if (_sbBatteryCtrl.text != sbBattery) _sbBatteryCtrl.text = sbBattery;
  }

  Future<void> _saveEpisodeDraftLocal(List<Map<String, dynamic>> panels) async {
    try {
      if (_draftAccount == null || _recoveryPending) return;
      final prefs = await SharedPreferences.getInstance();
      final draft = {
        'aspect_ratio': _aspectRatio,
        'watermark_text': _watermarkCtrl.text,
        'panels': panels,
        'known_server_uids': _knownServerUids.toList(),
        'cast': _cast
            .map(
              (c) => {
                'char_key': c.charKey,
                'display_name': c.displayName,
                'handle': c.handle,
                'avatar_url': c.avatarUrl,
                'avatar_color': c.avatarColor,
                'verified_tier': c.verifiedTier,
                'role_color': c.roleColor,
                'role_tag': c.roleTag,
                'is_protagonist': c.isProtagonist,
              },
            )
            .toList(),
        'classic_settings': _classicSettings,
        'selected_index': _selectedIdx,
        'updated_at': DateTime.now().toIso8601String(),
      };
      await prefs.setString(_episodeDraftKey, jsonEncode(draft));
    } catch (_) {}
  }

  Future<void> _clearEpisodeDraftLocal() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_episodeDraftKey);
    } catch (_) {}
  }

  Future<List<Map<String, dynamic>>?> _loadEpisodeDraftLocal() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_episodeDraftKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      _recoveryDraft = Map<String, dynamic>.from(decoded);
      final rawPanels = decoded['panels'];
      if (rawPanels is! List) return null;
      return rawPanels
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } catch (_) {
      return null;
    }
  }

  void _commitPanels(List<Map<String, dynamic>> next) {
    final normalized = [
      for (var i = 0; i < next.length; i++)
        {
          ...ClassicStudioLogic.cloneMap(next[i]),
          'sort_order': i + 1,
          'aspect_ratio': _aspectRatio,
          'doc_json': {
            ...((next[i]['doc_json'] as Map?)?.cast<String, dynamic>() ?? {}),
            'aspectRatio': _aspectRatio,
          },
        },
    ];
    _editGeneration++;
    setState(() => _history = _history.push(normalized));
    _syncInspectorControllersFromPanel(_selectedPanel);
    unawaited(_saveEpisodeDraftLocal(normalized));
  }

  Future<void> _loadStudio() async {
    if (_panels.isEmpty) {
      setState(() => _loading = true);
    }
    final generation = _editGeneration;
    final local = await _loadEpisodeDraftLocal();
    final pending =
        widget.playgroundDraft ?? await ClassicLocalDraftStore().load();
    final account = _draftAccount;
    final playground =
        account != null &&
            pending != null &&
            pending.targetsEpisode(account, widget.seriesId, widget.episodeId)
        ? pending
        : null;
    if (!mounted) return;
    _recoveryPending = local != null;
    try {
      final templatesResponse = await ApiService.get(
        'author/series/${widget.seriesId}/classic-templates',
        forceRefresh: true,
      );
      final sharedTemplates = templatesResponse.success
          ? ((templatesResponse.payload as Map?)?['templates'] as List?)
          : null;
      final res = await ApiService.get(
        ApiEndpoints.authorEpisodeClassicStudio(widget.episodeId),
        forceRefresh: true,
      );
      if (!mounted) return;
      if (res.success && res.data is Map<String, dynamic>) {
        final data = (res.payload as Map).cast<String, dynamic>();
        final ratio = (data['classic_aspect_ratio'] ?? '4:5').toString();
        final settings =
            (data['classic_settings'] as Map?)?.cast<String, dynamic>() ?? {};
        final wm = ClassicPanelTokens.clampWatermarkText(
          settings['watermark_text']?.toString(),
        );
        final templates = sharedTemplates == null
            ? ClassicFase6Logic.extractTemplatesFromSettings(settings)
            : sharedTemplates
                  .whereType<Map>()
                  .map((m) => m.cast<String, dynamic>())
                  .toList();
        final rawChars = (data['characters'] as List?) ?? const [];
        final parsedChars = rawChars
            .whereType<Map>()
            .map((e) => ClassicCastMember.fromJson(e.cast<String, dynamic>()))
            .toList();
        final rawPanels = (data['panels'] as List?) ?? const [];
        final parsedPanels = rawPanels
            .whereType<Map>()
            .map(
              (e) => ClassicStudioLogic.fromServerPanel(
                e.cast<String, dynamic>(),
                fallbackRatio: ratio,
              ),
            )
            .toList();
        _importedPlayground = playground;

        if (parsedPanels.isNotEmpty && generation == _editGeneration) {
          setState(() {
            _aspectRatio = ClassicPanelTokens.ratioSpec(ratio).ratio;
            _watermarkCtrl.text = wm;
            _classicSettings = Map<String, dynamic>.from(settings);
            _panelTemplates = templates;
            _cast = parsedChars;
            if (_cast.isNotEmpty) _activeSpeakerKey = _cast.first.charKey;
            _knownServerUids = parsedPanels
                .map((e) => (e['panel_uid'] ?? '').toString())
                .where((u) => u.isNotEmpty)
                .toSet();
            _history = ClassicUndoStack(parsedPanels, maxSteps: 25);
            _loading = false;
          });
          _aiSyncedSignature = _aiSignature();
          _syncInspectorControllersFromPanel(_selectedPanel);
          await _offerDraftRecovery(local);
          return;
        }
        _classicSettings = Map<String, dynamic>.from(settings);
        _panelTemplates = templates;
        _cast = parsedChars;
        if (local == null &&
            playground != null &&
            playground.panels.isNotEmpty &&
            generation == _editGeneration) {
          setState(() {
            _aspectRatio = playground.aspectRatio;
            _watermarkCtrl.text = playground.watermarkText;
            _history = ClassicUndoStack(
              playground.studioPanels(),
              maxSteps: 25,
            );
            _loading = false;
            if (_cast.isNotEmpty) _activeSpeakerKey = _cast.first.charKey;
          });
          _syncInspectorControllersFromPanel(_selectedPanel);
          await _saveEpisodeDraftLocal(_panels);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Draf Playground dibuka. Tekan Simpan & Render untuk menyimpannya ke akun.',
                ),
              ),
            );
          }
          return;
        }
      }
    } catch (_) {}

    if (_cast.isEmpty && widget.initialCharacters != null) {
      try {
        final decoded = jsonDecode(widget.initialCharacters!);
        if (decoded is List) {
          _cast = decoded
              .whereType<Map>()
              .map((e) => ClassicCastMember.fromJson(e.cast<String, dynamic>()))
              .toList();
        }
      } catch (_) {}
    }

    final migrated = _tryMigrateLegacyScript(widget.initialAuScript);
    final localDraftPanels = local;
    final initialPanels = migrated.isNotEmpty
        ? migrated
        : (localDraftPanels != null && localDraftPanels.isNotEmpty)
        ? localDraftPanels
        : (_panels.isNotEmpty ? _panels : [_makeStarterPanel()]);
    if (!mounted) return;
    setState(() {
      if (_cast.isNotEmpty && _activeSpeakerKey == 'me') {
        _activeSpeakerKey = _cast.first.charKey;
      }
      _history = ClassicUndoStack(initialPanels, maxSteps: 25);
      _loading = false;
    });
    _recoveryPending = false;
    if (_recoveryDraft != null) {
      final draft = _recoveryDraft!;
      _aspectRatio = ClassicPanelTokens.ratioSpec(
        '${draft['aspect_ratio'] ?? _aspectRatio}',
      ).ratio;
      _watermarkCtrl.text = '${draft['watermark_text'] ?? _watermarkCtrl.text}';
      _knownServerUids.addAll(
        ((draft['known_server_uids'] as List?) ?? []).map((v) => '$v'),
      );
      if (draft['cast'] is List) {
        _cast = (draft['cast'] as List)
            .whereType<Map>()
            .map(
              (raw) => ClassicCastMember.fromJson(raw.cast<String, dynamic>()),
            )
            .toList();
      }
    }
    _syncInspectorControllersFromPanel(_selectedPanel);
    if (localDraftPanels != null &&
        localDraftPanels.isNotEmpty &&
        migrated.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Draf lokal studio sebelumnya dipulihkan.'),
        ),
      );
    }
  }

  Future<void> _offerDraftRecovery(List<Map<String, dynamic>>? panels) async {
    if (!mounted || panels == null || _recoveryDraft == null) {
      _recoveryPending = false;
      return;
    }
    if (jsonEncode(panels) == jsonEncode(_panels)) {
      _recoveryPending = false;
      return;
    }
    final use = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Pulihkan draf lokal?'),
        content: const Text(
          'Ada perubahan pada perangkat ini yang belum sama dengan server.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Gunakan server'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Pulihkan draf'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (use == true) {
      final draft = _recoveryDraft!;
      setState(() {
        _aspectRatio = ClassicPanelTokens.ratioSpec(
          '${draft['aspect_ratio'] ?? _aspectRatio}',
        ).ratio;
        _watermarkCtrl.text =
            '${draft['watermark_text'] ?? _watermarkCtrl.text}';
        _knownServerUids.addAll(
          ((draft['known_server_uids'] as List?) ?? []).map((v) => '$v'),
        );
        _classicSettings =
            (draft['classic_settings'] as Map?)?.cast<String, dynamic>() ??
            _classicSettings;
        if (draft['cast'] is List) {
          _cast = (draft['cast'] as List)
              .whereType<Map>()
              .map(
                (raw) =>
                    ClassicCastMember.fromJson(raw.cast<String, dynamic>()),
              )
              .toList();
        }
        _selectedIdx = ((draft['selected_index'] as num?)?.toInt() ?? 0).clamp(
          0,
          (panels.length - 1).clamp(0, 100000),
        );
        _history = ClassicUndoStack(panels, maxSteps: 25);
      });
    } else {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_episodeDraftKey);
      if (raw != null) {
        await prefs.setString(
          '${_episodeDraftKey}_recovery_${DateTime.now().millisecondsSinceEpoch}',
          raw,
        );
      }
    }
    _recoveryPending = false;
    _syncInspectorControllersFromPanel(_selectedPanel);
  }

  List<Map<String, dynamic>> _tryMigrateLegacyScript(dynamic raw) {
    if (raw == null) return const [];
    return ClassicFase6Logic.convertLegacyAuScriptToPanels(
      raw,
      _cast,
      watermarkText: _watermarkCtrl.text,
    );
  }

  Map<String, dynamic> _makeStarterPanel() {
    final firstKey = _cast.isNotEmpty ? _cast.first.charKey : 'c_lead';
    return {
      'client_uid': ClassicStudioLogic.makeUid('slide'),
      'sort_order': 1,
      'mode': 'chat',
      'skin': 'imessage_glass',
      'theme': 'light',
      'aspect_ratio': _aspectRatio,
      'needs_rerender': true,
      'doc_json': {
        'contactId': firstKey,
        'statusBar': Map<String, dynamic>.from(
          ClassicStudioLogic.statusBarPresets['malam_2115']!,
        ),
        'messageArea': 'imessage',
        'watermarkText': ClassicPanelTokens.clampWatermarkText(
          _watermarkCtrl.text,
        ),
        'messages': <Map<String, dynamic>>[],
      },
    };
  }

  void _patchSelected(Map<String, dynamic> patch) {
    final cur = _selectedPanel;
    if (cur == null) return;
    final next = [
      for (var i = 0; i < _panels.length; i++)
        i == _selectedIdx
            ? {..._panels[i], ...patch, 'needs_rerender': true}
            : _panels[i],
    ];
    _commitPanels(next);
  }

  void _patchSelectedDoc(Map<String, dynamic> docPatch) {
    final cur = _selectedPanel;
    if (cur == null) return;
    final doc = ClassicStudioLogic.cloneMap(
      (cur['doc_json'] as Map?)?.cast<String, dynamic>() ?? {},
    )..addAll(docPatch);
    _patchSelected({'doc_json': doc});
  }

  void _addMessage() {
    final cur = _selectedPanel;
    if (cur == null) return;
    final text = _msgCtrl.text.trim();
    if (text.isEmpty && _msgKind == 'text' && _composerPhotos.isEmpty) return;
    final doc = (cur['doc_json'] as Map?)?.cast<String, dynamic>() ?? {};
    final msgs = ((doc['messages'] as List?) ?? const [])
        .whereType<Map>()
        .map((m) => m.cast<String, dynamic>())
        .toList();
    if (msgs.length >= 40) return;

    final sb = (doc['statusBar'] as Map?)?.cast<String, dynamic>() ?? const {};
    final defaultTime = (sb['time'] ?? '21:15').toString().trim();
    final isMe = _activeSpeakerKey == 'me';
    final speaker = _cast
        .where((c) => c.charKey == _activeSpeakerKey)
        .firstOrNull;
    msgs.add({
      'id': ClassicStudioLogic.makeUid('m'),
      'kind': _msgKind,
      'senderId': isMe ? 'me' : _activeSpeakerKey,
      'sender': isMe ? 'Kamu' : (speaker?.displayName ?? 'Karakter'),
      'text': _msgKind == 'typing' ? '...' : text,
      'time': defaultTime.isEmpty ? '21:15' : defaultTime,
      'isMe': isMe,
      if (_bubbleColor != 'auto') 'bubbleColor': _bubbleColor,
      if (_composerPhotos.isNotEmpty)
        'photos': List<String>.from(_composerPhotos),
      'status': 'read',
    });

    _patchSelectedDoc({
      if (!isMe && speaker != null) 'contactId': speaker.charKey,
      'messages': msgs,
    });
    _msgCtrl.clear();
    if (_composerPhotos.isNotEmpty) {
      setState(() => _composerPhotos.clear());
    }
  }

  void _moveMessage(int msgIdx, int delta) {
    final cur = _selectedPanel;
    if (cur == null) return;
    final doc = (cur['doc_json'] as Map?)?.cast<String, dynamic>() ?? {};
    final movedDoc = ClassicStudioLogic.moveChatMessage(
      doc,
      msgIdx,
      msgIdx + delta,
    );
    _patchSelectedDoc({'messages': movedDoc['messages']});
  }

  Future<void> _confirmAndDeleteMessage(int msgIdx, String label) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF181B26),
        title: const Text(
          'Konfirmasi Hapus Pesan',
          style: TextStyle(color: Colors.white, fontSize: 16),
        ),
        content: Text(
          'Yakin ingin menghapus $label?',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ya, Hapus'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final cur = _selectedPanel;
    if (cur == null) return;
    final doc = (cur['doc_json'] as Map?)?.cast<String, dynamic>() ?? {};
    final msgs = ((doc['messages'] as List?) ?? const [])
        .whereType<Map>()
        .map((m) => m.cast<String, dynamic>())
        .toList();
    if (msgIdx < 0 || msgIdx >= msgs.length) return;
    msgs.removeAt(msgIdx);
    _patchSelectedDoc({'messages': msgs});
  }

  Future<void> _confirmAndDeleteCurrentSlide() async {
    if (_panels.length <= 1) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF181B26),
        title: const Text(
          'Konfirmasi Hapus Slide',
          style: TextStyle(color: Colors.white, fontSize: 16),
        ),
        content: Text(
          'Yakin ingin menghapus Slide ${_selectedIdx + 1}/${_panels.length}?',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ya, Hapus'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final next = [
      for (var i = 0; i < _panels.length; i++)
        if (i != _selectedIdx) _panels[i],
    ];
    _commitPanels(next);
    setState(() {
      _selectedIdx = _selectedIdx.clamp(0, next.length - 1);
    });
  }

  Future<void> _openEditMessageSheet(int msgIdx) async {
    final cur = _selectedPanel;
    if (cur == null) return;
    final doc = (cur['doc_json'] as Map?)?.cast<String, dynamic>() ?? {};
    final msgs = ((doc['messages'] as List?) ?? const [])
        .whereType<Map>()
        .map((m) => m.cast<String, dynamic>())
        .toList();
    if (msgIdx < 0 || msgIdx >= msgs.length) return;
    final currentMsg = msgs[msgIdx];
    final updated = await showClassicRichMessageEditor(
      context,
      message: currentMsg,
      cast: _cast,
      messages: msgs,
    );
    if (updated == null || !mounted) return;
    msgs[msgIdx] = updated;
    _patchSelectedDoc({'messages': msgs});
  }

  void _splitCurrentSlide([int? splitAt]) {
    final cur = _selectedPanel;
    if (cur == null) return;
    final doc = (cur['doc_json'] as Map?)?.cast<String, dynamic>() ?? {};
    final msgs = (doc['messages'] as List?) ?? const [];
    if (msgs.length < 2) return;
    final targetIdx = splitAt ?? (msgs.length / 2).ceil();
    final split = ClassicStudioLogic.splitMessagesToNewSlide(
      cur,
      targetIdx,
      carryLastContext: true,
    );
    final next = ClassicStudioLogic.cloneMap({'list': _panels})['list'] as List;
    final list = next
        .whereType<Map>()
        .map((e) => e.cast<String, dynamic>())
        .toList();
    list[_selectedIdx] = split.currentUpdated;
    list.insert(_selectedIdx + 1, split.nextSlide);
    _commitPanels(list);
    setState(() => _selectedIdx = _selectedIdx + 1);
  }

  String? _extractR2KeyFromUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    var val = trimmed;
    if (val.startsWith('http://') || val.startsWith('https://')) {
      final parsed = Uri.tryParse(val);
      if (parsed == null) return null;
      val = parsed.path;
    }
    val = val
        .replaceFirst(RegExp(r'^/+'), '')
        .replaceFirst(
          RegExp(r'^(?:api/(?:v1/)?images/+|images/+)', caseSensitive: false),
          '',
        );
    return val.isEmpty ? null : val;
  }

  Future<void> _addOrEditCharacter({ClassicCastMember? existing}) async {
    final result = await showClassicCastEditorSheet(
      context,
      existing: existing,
    );
    if (result == null) return;
    final r2Key = _extractR2KeyFromUrl(result.avatarUrl);
    final payload = {
      'char_key': result.charKey,
      'display_name': result.displayName,
      'handle': result.handle,
      'avatar_r2_key': ?r2Key,
      'avatar_color': result.avatarColor,
      'role_color': result.roleColor,
      'verified_tier': result.verifiedTier,
      'sort_order': _cast.length,
    };
    if (existing == null) {
      final response = await ApiService.post(
        ApiEndpoints.authorClassicCharacters(widget.seriesId),
        body: payload,
      );
      if (!response.success) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(userMessage(response))));
        }
        return;
      }
      if (!mounted) return;
      setState(() {
        _cast = [..._cast, result];
        _activeSpeakerKey = result.charKey;
      });
    } else {
      final response = await ApiService.put(
        ApiEndpoints.authorClassicCharacterUpdate(
          widget.seriesId,
          existing.charKey,
        ),
        body: payload,
      );
      if (!mounted) return;
      if (!response.success) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(userMessage(response))));
        return;
      }
      setState(() {
        _cast = _cast
            .map((c) => c.charKey == existing.charKey ? result : c)
            .toList();
      });
    }
  }

  Future<void> _openOutlineQuickPaste() async {
    final cur = _selectedPanel;
    final generated = await showClassicOutlinePasteSheet(
      context,
      cast: _cast,
      activeSkin: (cur?['skin'] ?? 'imessage_glass').toString(),
      activeTheme: (cur?['theme'] ?? 'light').toString(),
      aspectRatio: _aspectRatio,
      watermarkText: _watermarkCtrl.text,
    );
    if (generated == null || generated.isEmpty) return;
    _commitPanels([..._panels, ...generated]);
  }

  Future<void> _openAi({bool inline = false}) async {
    if (_saving || _loading || _recoveryPending) return;
    if (_aiSyncedSignature != _aiSignature() &&
        !await _syncAndRenderDirty(render: false)) {
      return;
    }
    if (!mounted) return;
    var generation = _editGeneration;
    final account = _draftAccount;
    bool current() {
      if (!mounted || generation != _editGeneration || _saving) return false;
      try {
        return account == context.read<AuthProvider>().user?['id']?.toString();
      } catch (_) {
        return account == null;
      }
    }

    if (!current()) return;
    final targetId = (_selectedPanel ?? const <String, dynamic>{})['panel_uid']
        ?.toString();
    await AiStoryPartnerSheet.show(
      context,
      seriesId: widget.seriesId,
      episodeId: widget.episodeId,
      inlineTargetId: inline ? targetId : null,
      isCanvasCurrent: current,
      onDraftChanged: (_) async {
        if (!current()) return false;
        final response = await ApiService.get(
          ApiEndpoints.authorEpisodeClassicStudio(widget.episodeId),
          forceRefresh: true,
        );
        if (!current() || !response.success || response.payload is! Map) {
          return false;
        }
        final data = (response.payload as Map).cast<String, dynamic>();
        final panels = ((data['panels'] as List?) ?? [])
            .whereType<Map>()
            .map(
              (p) => ClassicStudioLogic.fromServerPanel(
                p.cast<String, dynamic>(),
                fallbackRatio: _aspectRatio,
              ),
            )
            .toList();
        setState(() {
          _history = ClassicUndoStack(panels, maxSteps: 25);
          _knownServerUids = panels
              .map((p) => '${p['panel_uid'] ?? ''}')
              .where((id) => id.isNotEmpty)
              .toSet();
          _selectedIdx = panels.isEmpty
              ? 0
              : _selectedIdx.clamp(0, panels.length - 1);
          _editGeneration++;
          generation = _editGeneration;
          _aiSyncedSignature = _aiSignature();
        });
        _syncInspectorControllersFromPanel(_selectedPanel);
        await _clearEpisodeDraftLocal();
        return true;
      },
    );
  }

  String _aiSignature() => jsonEncode({
    'panels': _panels,
    'ratio': _aspectRatio,
    'watermark': _watermarkCtrl.text,
    'settings': _classicSettings,
  });

  Future<bool> _syncAndRenderDirty({bool render = true}) async {
    if (_saving) return false;
    setState(() {
      _saving = true;
      _panelErrors = {};
    });
    try {
      final mergedSettings = <String, dynamic>{
        ..._classicSettings,
        'watermark_text': ClassicPanelTokens.clampWatermarkText(
          _watermarkCtrl.text,
        ),
        'panel_templates': _panelTemplates,
      };
      _classicSettings = mergedSettings;
      final settingsResponse = await ApiService.put(
        ApiEndpoints.authorEpisodeClassicSettings(widget.episodeId),
        body: {
          'classic_aspect_ratio': _aspectRatio,
          'classic_settings': mergedSettings,
        },
      );

      if (!settingsResponse.success) {
        throw StateError(userMessage(settingsResponse));
      }
      final savedList = <Map<String, dynamic>>[];
      final sourcePanels = _panels.map(ClassicStudioLogic.cloneMap).toList();
      final generation = _editGeneration;
      for (var pIdx = 0; pIdx < sourcePanels.length; pIdx++) {
        final panel = sourcePanels[pIdx];
        final pKey = (panel['panel_uid'] ?? panel['client_uid'] ?? '$pIdx')
            .toString();
        final doc =
            ClassicStudioLogic.cloneMap(
                (panel['doc_json'] as Map?)?.cast<String, dynamic>() ?? {},
              )
              ..['theme'] = panel['theme'] ?? 'light'
              ..['aspectRatio'] = _aspectRatio
              ..['watermarkText'] = ClassicPanelTokens.clampWatermarkText(
                _watermarkCtrl.text,
              );

        final body = {
          'client_uid': panel['client_uid'] ?? panel['panel_uid'],
          'mode': panel['mode'] ?? 'chat',
          'skin': panel['skin'] ?? 'imessage_glass',
          'source_kind': panel['source_kind'] ?? 'studio',
          'doc_json': doc,
        };
        final rawUid = panel['panel_uid']?.toString() ?? '';
        final pUid = _knownServerUids.contains(rawUid) ? rawUid : '';
        final res = pUid.isNotEmpty
            ? await ApiService.put(
                ApiEndpoints.authorClassicPanel(pUid),
                body: body,
              )
            : await ApiService.post(
                ApiEndpoints.authorEpisodeClassicPanels(widget.episodeId),
                body: body,
              );
        if (!res.success ||
            res.payload is! Map ||
            (res.payload as Map)['panel'] is! Map) {
          final errMsg = userMessage(res);
          if (mounted) {
            setState(() => _panelErrors = {..._panelErrors, pKey: errMsg});
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(errMsg),
                backgroundColor: Colors.redAccent,
              ),
            );
          }
          return false;
        }
        final serverPanel = ClassicStudioLogic.fromServerPanel(
          ((res.payload as Map)['panel'] as Map).cast<String, dynamic>(),
          fallbackRatio: _aspectRatio,
        );
        final saved = {
          ...panel,
          ...serverPanel,
          'client_uid': panel['client_uid'] ?? serverPanel['client_uid'],
          'doc_json': doc,
        };
        savedList.add(saved);
        final serverUid = '${saved['panel_uid'] ?? ''}';
        if (serverUid.isNotEmpty) _knownServerUids.add(serverUid);
        if (mounted) {
          final current = _panels.map(ClassicStudioLogic.cloneMap).toList();
          final index = current.indexWhere(
            (p) =>
                p['client_uid'] == panel['client_uid'] ||
                (p['panel_uid'] != null &&
                    p['panel_uid'] == panel['panel_uid']),
          );
          if (index >= 0) {
            current[index] = {
              ...current[index],
              'panel_uid': saved['panel_uid'],
              'client_uid': saved['client_uid'],
              'doc_hash': saved['doc_hash'],
            };
            setState(() => _history = ClassicUndoStack(current, maxSteps: 25));
            await _saveEpisodeDraftLocal(current);
          }
        }
      }

      final aliveUids = savedList
          .map((e) => e['panel_uid']?.toString() ?? '')
          .where((u) => u.isNotEmpty)
          .toSet();
      for (final oldUid in {..._knownServerUids}) {
        if (!aliveUids.contains(oldUid)) {
          final deleted = await ApiService.delete(
            ApiEndpoints.authorClassicPanel(oldUid),
          );
          if (!deleted.success) throw StateError(userMessage(deleted));
        }
      }
      _knownServerUids = aliveUids;

      final uids = savedList
          .map((e) => e['panel_uid']?.toString() ?? '')
          .where((u) => u.isNotEmpty)
          .toList();
      if (uids.length == savedList.length && uids.isNotEmpty) {
        final reordered = await ApiService.patch(
          ApiEndpoints.authorEpisodeClassicPanelsReorder(widget.episodeId),
          body: {'panel_uids': uids},
        );
        if (!reordered.success) throw StateError(userMessage(reordered));
      }

      final dirty = ClassicStudioLogic.findDirtyPanels(savedList);
      for (var i = 0; render && i < dirty.length; i++) {
        final panel = dirty[i];
        final pUid = panel['panel_uid']?.toString() ?? '';
        if (pUid.isEmpty || !mounted) continue;
        setState(
          () => _renderProgress = 'Render 1080px (${i + 1}/${dirty.length})...',
        );
        final captured = await _captureEngine.captureOffscreenWidget(
          ClassicSlideCanvas(
            mode: (panel['mode'] ?? 'chat').toString(),
            skin: (panel['skin'] ?? 'imessage_glass').toString(),
            theme: (panel['theme'] ?? 'light').toString(),
            aspectRatio: _aspectRatio,
            watermarkText: _watermarkCtrl.text,
            slideNumber: i + 1,
            cast: _cast,
            docJson: (panel['doc_json'] as Map).cast<String, dynamic>(),
          ),
          context: context,
          aspectRatio: _aspectRatio,
        );
        final tmp = File(
          '${Directory.systemTemp.path}/altverse_slide_${pUid}_${DateTime.now().millisecondsSinceEpoch}.jpg',
        );
        try {
          await tmp.writeAsBytes(captured.bytes, flush: true);
          final upRes = await ApiService.multipart(
            ApiEndpoints.authorClassicPanelRenderUpload(pUid),
            files: {'file': tmp},
            fields: {
              if ((panel['doc_hash'] ?? '').toString().isNotEmpty)
                'doc_hash': panel['doc_hash'].toString(),
            },
          );
          if (!upRes.success ||
              upRes.payload is! Map ||
              (upRes.payload as Map)['panel'] is! Map) {
            final errMsg = userMessage(upRes);
            if (mounted) {
              setState(() => _panelErrors = {..._panelErrors, pUid: errMsg});
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(errMsg),
                  backgroundColor: Colors.redAccent,
                ),
              );
            }
            return false;
          }
          final synced = ClassicStudioLogic.fromServerPanel(
            ((upRes.payload as Map)['panel'] as Map).cast<String, dynamic>(),
            fallbackRatio: _aspectRatio,
          );
          final idx = savedList.indexWhere((e) => e['panel_uid'] == pUid);
          if (idx >= 0) {
            savedList[idx] = {
              ...savedList[idx],
              ...synced,
              'needs_rerender': false,
            };
          }
        } finally {
          if (await tmp.exists()) await tmp.delete();
        }
      }

      final verify = await ApiService.get(
        ApiEndpoints.authorEpisodeClassicStudio(widget.episodeId),
        forceRefresh: true,
      );
      if (!verify.success) {
        throw StateError(
          'Slide sudah dikirim tetapi verifikasi belum berhasil. Coba sinkronkan lagi.',
        );
      }
      final readback = (verify.payload as Map?)?.cast<String, dynamic>() ?? {};
      final serverPanels = ((readback['panels'] as List?) ?? [])
          .whereType<Map>()
          .toList();
      final actual = [
        for (final panel in serverPanels) '${panel['panel_uid'] ?? ''}',
      ];
      if (jsonEncode(actual) != jsonEncode(uids)) {
        throw StateError(
          'Urutan slide belum sesuai di server. Coba sinkronkan lagi.',
        );
      }
      if (render &&
          serverPanels.any(
            (panel) =>
                panel['needs_rerender'] == true ||
                ['pending', 'failed'].contains(panel['render_status']),
          )) {
        throw StateError('Sebagian slide belum selesai dirender. Coba lagi.');
      }
      final unchanged = generation == _editGeneration;
      if (unchanged) {
        if (mounted) {
          setState(() => _history = ClassicUndoStack(savedList, maxSteps: 25));
        }
        await _clearEpisodeDraftLocal();
        _aiSyncedSignature = _aiSignature();
        final imported = _importedPlayground;
        if (imported != null) {
          try {
            await ClassicLocalDraftStore().clearIfUnchanged(imported);
            _importedPlayground = null;
          } catch (_) {}
        }
      } else {
        await _saveEpisodeDraftLocal(_panels);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              !render
                  ? 'Draf tersimpan. Render slide baru setelah meninjau hasil AI.'
                  : dirty.isEmpty
                  ? 'Semua slide sudah tersimpan & sinkron!'
                  : '${dirty.length} slide 1080px berhasil dirender & disimpan!',
            ),
            backgroundColor: Colors.green,
          ),
        );
      }
      return unchanged;
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              errorMessage(
                error,
                fallback:
                    error is StateError && !error.message.contains('Exception')
                    ? error.message
                    : 'Belum berhasil menyimpan semua slide. Tulisanmu tetap tersimpan. Coba lagi.',
              ),
            ),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
      await _saveEpisodeDraftLocal(_panels);
      return false;
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _renderProgress = null;
        });
      }
    }
  }

  Future<void> _exportSingleSlidePng() async {
    final cur = _selectedPanel;
    if (cur == null || _saving || _exportingZip) return;
    setState(() {
      _exportingZip = true;
      _renderProgress = 'Menyiapkan PNG Slide ${_selectedIdx + 1}...';
    });
    try {
      final ratio = (cur['aspect_ratio'] ?? _aspectRatio).toString();
      final captured = await _captureEngine.captureOffscreenWidget(
        ClassicSlideCanvas(
          mode: (cur['mode'] ?? 'chat').toString(),
          skin: (cur['skin'] ?? 'imessage_glass').toString(),
          theme: (cur['theme'] ?? 'light').toString(),
          aspectRatio: ratio,
          slideNumber: _selectedIdx + 1,
          watermarkText: _watermarkCtrl.text,
          cast: _cast,
          docJson:
              (cur['doc_json'] as Map?)?.cast<String, dynamic>() ?? const {},
        ),
        context: context,
        aspectRatio: ratio,
      );
      final dir = await getTemporaryDirectory();
      final ext = captured.mimeType.contains('png') ? 'png' : 'jpg';
      final file = File(
        '${dir.path}/altverse-slide-${_selectedIdx + 1}-${DateTime.now().millisecondsSinceEpoch}.$ext',
      );
      await file.writeAsBytes(captured.bytes, flush: true);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          text:
              '${widget.episodeTitle} - Slide ${_selectedIdx + 1}/${_panels.length}',
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _exportingZip = false;
          _renderProgress = null;
        });
      }
    }
  }

  Future<void> _publishEpisode() async {
    final ok = await _syncAndRenderDirty();
    if (!ok) return;
    final res = await ApiService.post(
      ApiEndpoints.authorEpisodePublish(widget.episodeId),
      body: {},
    );
    if (!mounted) return;
    if (res.success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Episode AU Classic berhasil dipublish!'),
          backgroundColor: Colors.green,
        ),
      );
      Navigator.pop(context, true);
    } else {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(userMessage(res))));
    }
  }

  IconData _fase6Icon(String mode) {
    switch (mode) {
      case 'profile':
        return Icons.person_outline;
      case 'story':
        return Icons.amp_stories_outlined;
      case 'story_notes':
        return Icons.sticky_note_2_outlined;
      case 'live':
        return Icons.videocam_outlined;
      case 'inbox':
        return Icons.inbox_outlined;
      case 'corpo':
        return Icons.business_center_outlined;
      default:
        return Icons.layers_outlined;
    }
  }

  Future<bool> _persistSeriesTemplates(
    List<Map<String, dynamic>> templates,
  ) async {
    final res = await ApiService.put(
      'author/series/${widget.seriesId}/classic-templates',
      body: {'templates': templates},
    );
    if (!res.success) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(userMessage(res))));
      }
      return false;
    }
    return true;
  }

  Future<void> _saveCurrentAsTemplate() async {
    final cur = _selectedPanel;
    if (cur == null) return;
    final defaultName = '${cur['mode'] ?? 'slide'} · ${cur['skin'] ?? ''}';
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _SaveTemplateDialog(defaultName: defaultName),
    );
    if (name == null || name.trim().isEmpty || !mounted) return;
    final updatedSettings = ClassicFase6Logic.savePanelAsTemplate(
      {..._classicSettings, 'panel_templates': _panelTemplates},
      name.trim(),
      cur,
    );
    final templates = ClassicFase6Logic.extractTemplatesFromSettings(
      updatedSettings,
    );
    if (!await _persistSeriesTemplates(templates) || !mounted) return;
    setState(() {
      _classicSettings = updatedSettings;
      _panelTemplates = templates;
    });
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Template panel tersimpan untuk seri ini!'),
        backgroundColor: Colors.green,
      ),
    );
  }

  void _applyTemplate(Map<String, dynamic> template) {
    final p = ClassicFase6Logic.instantiateTemplate(
      template,
      sortOrder: _panels.length + 1,
    );
    _commitPanels([..._panels, p]);
    setState(() => _selectedIdx = _panels.length - 1);
  }

  Future<void> _deleteTemplate(String id) async {
    final updatedSettings = ClassicFase6Logic.deleteTemplateFromSettings({
      ..._classicSettings,
      'panel_templates': _panelTemplates,
    }, id);
    final templates = ClassicFase6Logic.extractTemplatesFromSettings(
      updatedSettings,
    );
    if (!await _persistSeriesTemplates(templates) || !mounted) return;
    setState(() {
      _classicSettings = updatedSettings;
      _panelTemplates = templates;
    });
  }

  void _convertLegacyScriptManual() {
    final converted = _tryMigrateLegacyScript(widget.initialAuScript);
    if (converted.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Tidak ada blok naskah lama yang terbaca.'),
        ),
      );
      return;
    }
    final next = [..._panels, ...converted];
    _commitPanels(next);
    setState(() => _selectedIdx = next.length - converted.length);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '${converted.length} panel dari naskah lama ditambahkan.',
        ),
        backgroundColor: Colors.green,
      ),
    );
  }

  Future<void> _exportPromoPackZip() async {
    if (_exportingZip || _panels.isEmpty) return;
    setState(() => _exportingZip = true);
    try {
      final slides = <ClassicPromoSlideBytes>[];
      for (var i = 0; i < _panels.length; i++) {
        if (!mounted) return;
        final panel = _panels[i];
        setState(
          () => _renderProgress = 'Promo ZIP (${i + 1}/${_panels.length})...',
        );
        final ratio = (panel['aspect_ratio'] ?? _aspectRatio).toString();
        final captured = await _captureEngine.captureOffscreenWidget(
          ClassicSlideCanvas(
            mode: (panel['mode'] ?? 'chat').toString(),
            skin: (panel['skin'] ?? 'imessage_glass').toString(),
            theme: (panel['theme'] ?? 'light').toString(),
            aspectRatio: ratio,
            slideNumber: i + 1,
            watermarkText: _watermarkCtrl.text,
            cast: _cast,
            docJson:
                (panel['doc_json'] as Map?)?.cast<String, dynamic>() ??
                const {},
          ),
          context: context,
          aspectRatio: ratio,
        );
        slides.add(
          ClassicPromoSlideBytes(
            index: i + 1,
            mimeType: captured.mimeType,
            bytes: Uint8List.fromList(captured.bytes),
          ),
        );
      }
      final zipBytes = ClassicFase6Logic.buildPromoPackZipBytes(
        seriesTitle: 'AU Classic',
        episodeTitle: widget.episodeTitle,
        slides: slides,
        watermarkText: _watermarkCtrl.text,
      );
      final dir = await getTemporaryDirectory();
      final zipFile = File(
        '${dir.path}/altverse-promo-ep${widget.episodeId}-${DateTime.now().millisecondsSinceEpoch}.zip',
      );
      await zipFile.writeAsBytes(zipBytes, flush: true);
      final caption = ClassicFase6Logic.buildPromoCaption(
        seriesTitle: 'AU Classic',
        episodeTitle: widget.episodeTitle,
        panelCount: slides.length,
        watermarkText: _watermarkCtrl.text,
      );
      await SharePlus.instance.share(
        ShareParams(files: [XFile(zipFile.path)], text: caption),
      );
    } finally {
      if (mounted) {
        setState(() {
          _exportingZip = false;
          _renderProgress = null;
        });
      }
    }
  }

  void _moveSlide(int delta) {
    final target = _selectedIdx + delta;
    if (target < 0 || target >= _panels.length) return;
    final next = _panels.map(ClassicStudioLogic.cloneMap).toList();
    final moved = next.removeAt(_selectedIdx);
    next.insert(target, moved);
    _commitPanels(next);
    setState(() => _selectedIdx = target);
  }

  void _insertChatSlide() {
    final next = _panels.map(ClassicStudioLogic.cloneMap).toList();
    final starter = _makeStarterPanel();
    final current = _selectedPanel;
    if (current != null) {
      final doc = ClassicStudioLogic.cloneMap(
        (current['doc_json'] as Map?)?.cast<String, dynamic>() ?? {},
      );
      final messages = (doc['messages'] as List?) ?? [];
      doc['messages'] = messages.isEmpty
          ? <dynamic>[]
          : [
              {
                ...Map<String, dynamic>.from(messages.last as Map),
                'id': ClassicStudioLogic.makeUid('context'),
              },
            ];
      starter['skin'] = current['skin'];
      starter['theme'] = current['theme'];
      starter['doc_json'] = doc;
    }
    next.insert(_selectedIdx + 1, starter);
    _commitPanels(next);
    setState(() => _selectedIdx++);
  }

  Widget _anchoredComposer() => SafeArea(
    top: false,
    child: Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: const Color(0xFF191D28),
        border: Border(
          top: BorderSide(color: Colors.white.withValues(alpha: .12)),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 34,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: const Text('Kamu'),
                    selected: _activeSpeakerKey == 'me',
                    onSelected: (_) => setState(() => _activeSpeakerKey = 'me'),
                  ),
                ),
                for (final cast in _cast)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(cast.displayName),
                      selected: _activeSpeakerKey == cast.charKey,
                      onSelected: (_) =>
                          setState(() => _activeSpeakerKey = cast.charKey),
                    ),
                  ),
                TextButton.icon(
                  onPressed: () => _addOrEditCharacter(),
                  icon: const Icon(Icons.person_add_alt, size: 16),
                  label: const Text('Tokoh'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              PopupMenuButton<String>(
                tooltip: 'Jenis pesan',
                icon: const Icon(
                  Icons.add_circle_outline,
                  color: Colors.white70,
                ),
                onSelected: (v) {
                  if (v == 'photo') {
                    _pickComposerPhoto();
                  } else {
                    setState(() => _msgKind = v);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'text', child: Text('Teks')),
                  PopupMenuItem(
                    value: 'separator',
                    child: Text('Pemisah waktu'),
                  ),
                  PopupMenuItem(value: 'voice', child: Text('Voice note')),
                  PopupMenuItem(
                    value: 'typing',
                    child: Text('Sedang mengetik'),
                  ),
                  PopupMenuItem(value: 'photo', child: Text('Foto')),
                ],
              ),
              Expanded(
                child: TextField(
                  key: const Key('classic_mobile_composer'),
                  controller: _msgCtrl,
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: _msgKind == 'text'
                        ? 'Tulis pesan...'
                        : 'Pesan $_msgKind',
                    hintStyle: const TextStyle(color: Colors.white54),
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: .05),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                  onSubmitted: (_) => _addMessage(),
                ),
              ),
              IconButton.filled(
                key: const Key('classic_mobile_send'),
                onPressed: _saving ? null : _addMessage,
                icon: const Icon(Icons.arrow_upward),
              ),
            ],
          ),
          if (_composerPhotos.isNotEmpty)
            Text(
              '${_composerPhotos.length} foto siap dikirim',
              style: const TextStyle(color: Colors.white70, fontSize: 10),
            ),
        ],
      ),
    ),
  );
  Future<void> _pickComposerPhoto() async {
    final file = await ImageService.pickForUpload();
    if (file == null) return;
    final res = await ApiService.uploadMedia(file);
    if (!mounted) return;
    if (!res.success) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(userMessage(res))));
      return;
    }
    final payload = (res.payload as Map?) ?? {};
    final url = payload['public_url'] ?? payload['url'];
    if (url is String) setState(() => _composerPhotos.add(url));
  }

  void _openCarouselPreview() {
    showDialog<void>(
      context: context,
      builder: (_) => Dialog.fullscreen(
        backgroundColor: const Color(0xFF0E1017),
        child: SafeArea(
          child: ClassicQcCarouselPreviewSheet(
            title: 'QC Carousel Slide',
            aspectRatio: _aspectRatio,
            watermarkText: _watermarkCtrl.text,
            panels: _panels,
            cast: _cast,
          ),
        ),
      ),
    );
  }

  void _undo() => setState(() => _history = _history.undo());

  void _redo() => setState(() => _history = _history.redo());

  void _togglePreview() => setState(() => _isPreviewMode = !_isPreviewMode);

  @override
  Widget build(BuildContext context) {
    final cur = _selectedPanel;
    final dirtyCount = ClassicStudioLogic.findDirtyPanels(_panels).length;
    final statusSubtitle =
        _renderProgress ??
        'Slide ${_panels.isEmpty ? 0 : _selectedIdx + 1}/${_panels.length} · ${_panelErrors.isNotEmpty
            ? 'Ada slide gagal render/simpan'
            : dirtyCount == 0
            ? 'Tersimpan & sinkron'
            : '$dirtyCount belum render'}';
    final curKey = cur == null
        ? ''
        : (cur['panel_uid'] ?? cur['client_uid'] ?? '$_selectedIdx').toString();
    final curErr = curKey.isNotEmpty ? _panelErrors[curKey] : null;
    final compact = MediaQuery.sizeOf(context).width < 760;
    final toolbarButtonStyle = TextButton.styleFrom(
      minimumSize: const Size(48, 48),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
    );
    final saveAction = TextButton(
      style: toolbarButtonStyle,
      onPressed: _loading || _saving ? null : _syncAndRenderDirty,
      child: Text(_saving ? 'Menyimpan…' : 'Simpan'),
    );
    final publishAction = TextButton(
      style: toolbarButtonStyle,
      onPressed: _loading || _saving ? null : _publishEpisode,
      child: const Text('Publish'),
    );
    return Scaffold(
      backgroundColor: const Color(0xFF0D0F14),
      appBar: AppBar(
        backgroundColor: const Color(0xFF12151E),
        foregroundColor: Colors.white,
        centerTitle: false,
        titleSpacing: compact ? 8 : null,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.episodeTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15, color: Colors.white),
            ),
            Text(
              statusSubtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                color: _panelErrors.isNotEmpty
                    ? Colors.redAccent
                    : Colors.white70,
              ),
            ),
          ],
        ),
        bottom: compact
            ? PreferredSize(
                preferredSize: const Size.fromHeight(48),
                child: Row(
                  children: [
                    Expanded(child: saveAction),
                    Expanded(child: publishAction),
                  ],
                ),
              )
            : null,
        actions: [
          if (!compact) ...[
            IconButton(
              onPressed: _history.past.isEmpty ? null : _undo,
              icon: const Icon(Icons.undo_rounded),
              tooltip: 'Urungkan perubahan',
            ),
            IconButton(
              onPressed: _history.future.isEmpty ? null : _redo,
              icon: const Icon(Icons.redo_rounded),
              tooltip: 'Ulangi perubahan',
            ),
            IconButton(
              onPressed: _openOutlineQuickPaste,
              icon: const Icon(Icons.assignment_outlined),
              tooltip: 'Quick Paste Outline',
            ),
            IconButton(
              onPressed: cur == null || _saving || _exportingZip
                  ? null
                  : _exportSingleSlidePng,
              icon: const Icon(Icons.download_outlined),
              tooltip: 'Unduh / Bagikan PNG Slide Ini',
            ),
            IconButton(
              onPressed: _panels.isEmpty ? null : _openCarouselPreview,
              icon: const Icon(Icons.view_carousel_rounded),
              tooltip: 'QC Carousel Pembaca',
            ),
            IconButton(
              onPressed: _togglePreview,
              icon: Icon(
                _isPreviewMode
                    ? Icons.edit_outlined
                    : Icons.visibility_outlined,
              ),
              tooltip: 'Pratinjau Pembaca',
            ),
          ],
          if (!compact) ...[saveAction, publishAction],
          PopupMenuButton<String>(
            tooltip: 'Menu Lanjutan',
            onSelected: (val) {
              if (val == 'undo') {
                _undo();
              } else if (val == 'redo') {
                _redo();
              } else if (val == 'outline') {
                _openOutlineQuickPaste();
              } else if (val == 'carousel') {
                _openCarouselPreview();
              } else if (val == 'preview') {
                _togglePreview();
              } else if (val == 'single_png') {
                _exportSingleSlidePng();
              } else if (val == 'promo_zip') {
                _exportPromoPackZip();
              } else if (val == 'convert_legacy') {
                _convertLegacyScriptManual();
              } else if (val == 'episode_music') {
                showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (context) => SafeArea(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.only(
                        bottom: MediaQuery.viewInsetsOf(context).bottom + 16,
                      ),
                      child: EpisodeMusicPicker(episodeId: widget.episodeId),
                    ),
                  ),
                );
              }
            },
            itemBuilder: (_) => [
              if (compact) ...[
                PopupMenuItem(
                  value: 'undo',
                  enabled: _history.past.isNotEmpty,
                  child: const Text('Urungkan perubahan'),
                ),
                PopupMenuItem(
                  value: 'redo',
                  enabled: _history.future.isNotEmpty,
                  child: const Text('Ulangi perubahan'),
                ),
                const PopupMenuItem(
                  value: 'outline',
                  child: Text('Tempel outline'),
                ),
                PopupMenuItem(
                  value: 'carousel',
                  enabled: _panels.isNotEmpty,
                  child: const Text('QC Carousel Pembaca'),
                ),
                PopupMenuItem(
                  value: 'preview',
                  child: Text(
                    _isPreviewMode ? 'Kembali ke Editor' : 'Pratinjau Pembaca',
                  ),
                ),
              ],
              const PopupMenuItem(
                value: 'episode_music',
                child: Text('Musik latar episode'),
              ),
              PopupMenuItem(
                value: 'single_png',
                enabled: cur != null && !_saving && !_exportingZip,
                child: const Text('Unduh / Bagikan PNG Slide Ini'),
              ),
              PopupMenuItem(
                value: 'promo_zip',
                enabled: !_exportingZip && _panels.isNotEmpty,
                child: const Text('Export Promo Pack ZIP (Lokal)'),
              ),
              if (widget.initialAuScript != null)
                const PopupMenuItem(
                  value: 'convert_legacy',
                  child: Text('Konversi Naskah Lama'),
                ),
            ],
          ),
        ],
      ),
      bottomNavigationBar:
          compact &&
              !_isPreviewMode &&
              cur != null &&
              (cur['mode'] == null || cur['mode'] == 'chat')
          ? _anchoredComposer()
          : null,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(14),
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _saving || _recoveryPending ? null : _openAi,
                      icon: const Icon(Icons.psychology_outlined),
                      label: const Text('Teman Diskusi AI'),
                    ),
                    TextButton(
                      onPressed: _saving || cur == null || _recoveryPending
                          ? null
                          : () => _openAi(inline: true),
                      child: const Text('Poles panel ini dengan AI'),
                    ),
                  ],
                ),
                const Padding(
                  padding: EdgeInsets.only(top: 8, bottom: 8),
                  child: Text(
                    'Tombol Simpan juga merender slide. Pada episode terbit, render, pengurutan, atau penghapusan slide yang tersimpan langsung terlihat oleh pembaca.',
                    style: TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ),
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Geser slide ke kiri',
                      onPressed: _selectedIdx > 0 ? () => _moveSlide(-1) : null,
                      icon: const Icon(Icons.chevron_left, color: Colors.white),
                    ),
                    Expanded(
                      child: Text(
                        'Slide ${_selectedIdx + 1} / ${_panels.length}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _insertChatSlide,
                      icon: const Icon(Icons.add),
                      label: const Text('Sisipkan slide'),
                    ),
                    IconButton(
                      tooltip: 'Geser slide ke kanan',
                      onPressed: _selectedIdx < _panels.length - 1
                          ? () => _moveSlide(1)
                          : null,
                      icon: const Icon(
                        Icons.chevron_right,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
                // Slide Strip
                SizedBox(
                  height: 44,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount:
                        _panels.length + 7 + ClassicFase6Logic.modeMetas.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (_, idx) {
                      if (idx == _panels.length) {
                        return ActionChip(
                          avatar: const Icon(Icons.add, size: 16),
                          label: const Text('Slide Chat'),
                          onPressed: () {
                            _commitPanels([..._panels, _makeStarterPanel()]);
                            setState(() => _selectedIdx = _panels.length - 1);
                          },
                        );
                      }
                      if (idx == _panels.length + 1) {
                        return ActionChip(
                          avatar: const Icon(Icons.campaign_outlined, size: 16),
                          label: const Text('Post Medsos'),
                          onPressed: () {
                            final postPanel =
                                ClassicStudioLogic.createStarterPostPanel(
                                  _cast,
                                  aspectRatio: _aspectRatio,
                                  watermarkText: _watermarkCtrl.text,
                                );
                            _commitPanels([..._panels, postPanel]);
                            setState(() => _selectedIdx = _panels.length - 1);
                          },
                        );
                      }
                      if (idx == _panels.length + 2) {
                        return ActionChip(
                          avatar: const Icon(Icons.notes_rounded, size: 16),
                          label: const Text('Narasi'),
                          onPressed: () {
                            final narPanel =
                                ClassicStudioLogic.createStarterNarrationPanel(
                                  aspectRatio: _aspectRatio,
                                  watermarkText: _watermarkCtrl.text,
                                );
                            _commitPanels([..._panels, narPanel]);
                            setState(() => _selectedIdx = _panels.length - 1);
                          },
                        );
                      }
                      if (idx == _panels.length + 3) {
                        return ActionChip(
                          avatar: const Icon(
                            Icons.lock_clock_outlined,
                            size: 16,
                          ),
                          label: const Text('Lockscreen'),
                          onPressed: () {
                            final lockPanel =
                                ClassicStudioLogic.createStarterLockscreenPanel(
                                  _cast,
                                  aspectRatio: _aspectRatio,
                                  watermarkText: _watermarkCtrl.text,
                                );
                            _commitPanels([..._panels, lockPanel]);
                            setState(() => _selectedIdx = _panels.length - 1);
                          },
                        );
                      }
                      if (idx == _panels.length + 4) {
                        return ActionChip(
                          avatar: const Icon(Icons.call_outlined, size: 16),
                          label: const Text('Call'),
                          onPressed: () {
                            final callPanel =
                                ClassicStudioLogic.createStarterCallPanel(
                                  _cast,
                                  aspectRatio: _aspectRatio,
                                  watermarkText: _watermarkCtrl.text,
                                );
                            _commitPanels([..._panels, callPanel]);
                            setState(() => _selectedIdx = _panels.length - 1);
                          },
                        );
                      }
                      if (idx == _panels.length + 5) {
                        return ActionChip(
                          avatar: const Icon(Icons.title_rounded, size: 16),
                          label: const Text('Cover'),
                          onPressed: () {
                            final covPanel =
                                ClassicStudioLogic.createStarterCoverPanel(
                                  title: widget.episodeTitle,
                                  aspectRatio: _aspectRatio,
                                  watermarkText: _watermarkCtrl.text,
                                );
                            _commitPanels([..._panels, covPanel]);
                            setState(() => _selectedIdx = _panels.length - 1);
                          },
                        );
                      }
                      if (idx == _panels.length + 6) {
                        return ActionChip(
                          avatar: const Icon(
                            Icons.photo_library_outlined,
                            size: 16,
                          ),
                          label: const Text('Foto'),
                          onPressed: () {
                            final imgPanel =
                                ClassicStudioLogic.createStarterImagePanel(
                                  '',
                                  aspectRatio: _aspectRatio,
                                  watermarkText: _watermarkCtrl.text,
                                );
                            _commitPanels([..._panels, imgPanel]);
                            setState(() => _selectedIdx = _panels.length - 1);
                          },
                        );
                      }
                      final f6Idx = idx - (_panels.length + 7);
                      if (f6Idx >= 0 &&
                          f6Idx < ClassicFase6Logic.modeMetas.length) {
                        final meta = ClassicFase6Logic.modeMetas[f6Idx];
                        return ActionChip(
                          avatar: Icon(_fase6Icon(meta.id), size: 16),
                          label: Text(meta.shortLabel),
                          onPressed: () {
                            final panel = ClassicFase6Logic.createStarterPanel(
                              mode: meta.id,
                              skin: meta.defaultSkin,
                              cast: _cast,
                              watermarkText: _watermarkCtrl.text,
                              sortOrder: _panels.length + 1,
                            );
                            _commitPanels([..._panels, panel]);
                            setState(() => _selectedIdx = _panels.length - 1);
                          },
                        );
                      }
                      final active = idx == _selectedIdx;
                      return ChoiceChip(
                        label: Text('Slide ${idx + 1}/${_panels.length}'),
                        selected: active,
                        onSelected: (_) {
                          setState(() => _selectedIdx = idx);
                          _syncInspectorControllersFromPanel(_panels[idx]);
                        },
                      );
                    },
                  ),
                ),
                if (curErr != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.redAccent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: Colors.redAccent.withValues(alpha: 0.5),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.error_outline,
                          color: Colors.redAccent,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            curErr,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: _saving ? null : _syncAndRenderDirty,
                          child: const Text('Coba lagi'),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                // Live Preview (tap dialog in edit mode to open Edit Blok sheet)
                if (cur != null)
                  Center(
                    child: FittedBox(
                      child: GestureDetector(
                        onTap: null,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(24),
                          child: ClassicSlideCanvas(
                            mode: (cur['mode'] ?? 'chat').toString(),
                            skin: (cur['skin'] ?? 'imessage_glass').toString(),
                            theme: (cur['theme'] ?? 'light').toString(),
                            aspectRatio: (cur['aspect_ratio'] ?? _aspectRatio)
                                .toString(),
                            watermarkText: _watermarkCtrl.text,
                            slideNumber: _selectedIdx + 1,
                            cast: _cast,
                            docJson: (cur['doc_json'] as Map)
                                .cast<String, dynamic>(),
                            onMessageSelect: _isPreviewMode
                                ? null
                                : _openEditMessageSheet,
                          ),
                        ),
                      ),
                    ),
                  ),
                if (!_isPreviewMode &&
                    cur != null &&
                    (cur['mode'] == null || cur['mode'] == 'chat')) ...[
                  const SizedBox(height: 10),
                  Builder(
                    builder: (_) {
                      final doc =
                          (cur['doc_json'] as Map?)?.cast<String, dynamic>() ??
                          const {};
                      final msgs = ((doc['messages'] as List?) ?? const [])
                          .whereType<Map>()
                          .map((m) => m.cast<String, dynamic>())
                          .toList();
                      final overridesRaw =
                          (doc['participantNameOverrides'] as Map?) ?? const {};
                      final overrides = {
                        for (final e in overridesRaw.entries)
                          e.key.toString(): e.value.toString(),
                      };
                      if (msgs.isEmpty) {
                        return Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.04),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.08),
                            ),
                          ),
                          child: const Text(
                            'Slide masih kosong. Ketik dialog pertamamu di kolom bawah, lalu ketuk Kirim.',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        );
                      }
                      return Column(
                        children: [
                          for (var mIdx = 0; mIdx < msgs.length; mIdx++)
                            Builder(
                              builder: (_) {
                                final m = msgs[mIdx];
                                final isMe =
                                    m['isMe'] == true || m['is_me'] == true;
                                final liveName = isMe
                                    ? 'Kamu'
                                    : ClassicStudioLogic.resolveParticipant(
                                        _cast,
                                        (m['senderId'] ??
                                                m['sender'] ??
                                                doc['contactId'] ??
                                                '')
                                            .toString(),
                                        overrides: overrides,
                                      ).displayName;
                                return Container(
                                  margin: const EdgeInsets.only(bottom: 6),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.04),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: Colors.white.withValues(
                                        alpha: 0.08,
                                      ),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: InkWell(
                                          onTap: () =>
                                              _openEditMessageSheet(mIdx),
                                          child: Text(
                                            '#${mIdx + 1} $liveName: ${(m['text'] ?? '').toString()}',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 12.5,
                                            ),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ),
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(
                                          minWidth: 28,
                                          minHeight: 28,
                                        ),
                                        tooltip: 'Naikkan',
                                        onPressed: mIdx == 0
                                            ? null
                                            : () => _moveMessage(mIdx, -1),
                                        icon: const Icon(
                                          Icons.arrow_upward,
                                          size: 15,
                                          color: Colors.white70,
                                        ),
                                      ),
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(
                                          minWidth: 28,
                                          minHeight: 28,
                                        ),
                                        tooltip: 'Turunkan',
                                        onPressed: mIdx == msgs.length - 1
                                            ? null
                                            : () => _moveMessage(mIdx, 1),
                                        icon: const Icon(
                                          Icons.arrow_downward,
                                          size: 15,
                                          color: Colors.white70,
                                        ),
                                      ),
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(
                                          minWidth: 28,
                                          minHeight: 28,
                                        ),
                                        tooltip: 'Edit',
                                        onPressed: () =>
                                            _openEditMessageSheet(mIdx),
                                        icon: const Icon(
                                          Icons.edit_outlined,
                                          size: 15,
                                          color: Colors.lightBlueAccent,
                                        ),
                                      ),
                                      if (mIdx > 0)
                                        IconButton(
                                          visualDensity: VisualDensity.compact,
                                          padding: EdgeInsets.zero,
                                          constraints: const BoxConstraints(
                                            minWidth: 28,
                                            minHeight: 28,
                                          ),
                                          tooltip:
                                              'Pindah ke Slide Baru mulai dari pesan ini',
                                          onPressed: () =>
                                              _splitCurrentSlide(mIdx),
                                          icon: const Icon(
                                            Icons.content_cut,
                                            size: 15,
                                            color: Colors.amberAccent,
                                          ),
                                        ),
                                      TextButton(
                                        style: TextButton.styleFrom(
                                          foregroundColor: Colors.redAccent,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                          ),
                                          minimumSize: const Size(0, 28),
                                          tapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                        ),
                                        onPressed: () => _confirmAndDeleteMessage(
                                          mIdx,
                                          'Pesan #${mIdx + 1} dari $liveName',
                                        ),
                                        child: const Text(
                                          'Hapus',
                                          style: TextStyle(fontSize: 11),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                        ],
                      );
                    },
                  ),
                ],
                const SizedBox(height: 14),
                // 1-Tap Cast Bar
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (cur?['mode'] == null || cur?['mode'] == 'chat')
                      ChoiceChip(
                        label: const Text('Kamu (Kanan)'),
                        selected: _activeSpeakerKey == 'me',
                        onSelected: (_) =>
                            setState(() => _activeSpeakerKey = 'me'),
                      ),
                    for (final c in _cast)
                      InputChip(
                        label: Text(c.displayName),
                        selected:
                            cur?['mode'] == 'post' || cur?['mode'] == 'call'
                            ? ((cur?['doc_json'] as Map?)?['contactId'] ??
                                      '') ==
                                  c.charKey
                            : _activeSpeakerKey == c.charKey,
                        onSelected: (_) {
                          setState(() => _activeSpeakerKey = c.charKey);
                          if (cur?['mode'] == 'post' ||
                              cur?['mode'] == 'call') {
                            _patchSelectedDoc({'contactId': c.charKey});
                          }
                        },
                        onPressed: () {
                          setState(() => _activeSpeakerKey = c.charKey);
                          if (cur?['mode'] == 'post' ||
                              cur?['mode'] == 'call') {
                            _patchSelectedDoc({'contactId': c.charKey});
                          }
                        },
                        deleteIcon: const Icon(Icons.edit, size: 14),
                        onDeleted: () => _addOrEditCharacter(existing: c),
                      ),
                    ActionChip(
                      avatar: const Icon(Icons.person_add_alt, size: 16),
                      label: const Text('Tokoh'),
                      onPressed: () => _addOrEditCharacter(),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (cur != null && cur['mode'] == 'post')
                  ClassicPostEditorPanel(
                    panelUid:
                        (cur['panel_uid'] ??
                                cur['client_uid'] ??
                                '$_selectedIdx')
                            .toString(),
                    panel: cur,
                    cast: _cast,
                    onPatchDoc: _patchSelectedDoc,
                  )
                else if (cur != null &&
                    (cur['mode'] == 'narration' ||
                        cur['mode'] == 'lockscreen' ||
                        cur['mode'] == 'call'))
                  ClassicFase3EditorPanel(
                    panelUid:
                        (cur['panel_uid'] ??
                                cur['client_uid'] ??
                                '$_selectedIdx')
                            .toString(),
                    panel: cur,
                    cast: _cast,
                    onPatchDoc: _patchSelectedDoc,
                  )
                else if (cur != null && cur['mode'] == 'image')
                  ClassicFase4EditorPanel(
                    seriesId: widget.seriesId,
                    episodeId: widget.episodeId,
                    panelUid:
                        (cur['panel_uid'] ??
                                cur['client_uid'] ??
                                '$_selectedIdx')
                            .toString(),
                    panel: cur,
                    onPatchDoc: _patchSelectedDoc,
                    onPanelsAdded: (added) {
                      final mapped = added
                          .map(
                            (raw) => ClassicStudioLogic.fromServerPanel(
                              raw,
                              fallbackRatio: _aspectRatio,
                            ),
                          )
                          .toList();
                      _knownServerUids.addAll(
                        mapped
                            .map((p) => '${p['panel_uid'] ?? ''}')
                            .where((uid) => uid.isNotEmpty),
                      );
                      final next = [..._panels, ...mapped];
                      _commitPanels(next);
                      if (mapped.isNotEmpty) {
                        setState(() => _selectedIdx = next.length - 1);
                      }
                    },
                  )
                else if (cur != null &&
                    ClassicFase6Logic.isFase6Mode(cur['mode']?.toString()))
                  ClassicFase6EditorPanel(
                    key: ValueKey(
                      'f6_${cur['panel_uid'] ?? cur['client_uid'] ?? _selectedIdx}',
                    ),
                    panel: cur,
                    cast: _cast,
                    onPatchDoc: _patchSelectedDoc,
                    onChangeSkin: (v) => _patchSelected({'skin': v}),
                  )
                else if (!compact)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          DropdownButton<String>(
                            value: _msgKind,
                            dropdownColor: const Color(0xFF1C202B),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: 'text',
                                child: Text('Teks'),
                              ),
                              DropdownMenuItem(
                                value: 'separator',
                                child: Text('Pemisah'),
                              ),
                              DropdownMenuItem(
                                value: 'voice',
                                child: Text('Voice'),
                              ),
                              DropdownMenuItem(
                                value: 'typing',
                                child: Text('Ketik...'),
                              ),
                              DropdownMenuItem(
                                value: 'call_pill',
                                child: Text('Panggilan'),
                              ),
                            ],
                            onChanged: (v) {
                              if (v != null) setState(() => _msgKind = v);
                            },
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _msgCtrl,
                              style: const TextStyle(color: Colors.white),
                              decoration: const InputDecoration(
                                hintText: 'Tulis pesan...',
                                hintStyle: TextStyle(color: Colors.white54),
                                border: OutlineInputBorder(),
                              ),
                              onSubmitted: (_) => _addMessage(),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filled(
                            onPressed: _uploadingComposerPhoto
                                ? null
                                : _addMessage,
                            icon: const Icon(Icons.send_rounded),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          DropdownButton<String>(
                            value: _bubbleColor,
                            dropdownColor: const Color(0xFF1C202B),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: 'auto',
                                child: Text('Bubble: Auto'),
                              ),
                              DropdownMenuItem(
                                value: 'blue',
                                child: Text('Bubble: Biru'),
                              ),
                              DropdownMenuItem(
                                value: 'green',
                                child: Text('Bubble: Hijau'),
                              ),
                              DropdownMenuItem(
                                value: 'gray',
                                child: Text('Bubble: Abu-abu'),
                              ),
                            ],
                            onChanged: (v) {
                              if (v != null) setState(() => _bubbleColor = v);
                            },
                          ),
                          const SizedBox(width: 10),
                          OutlinedButton.icon(
                            onPressed:
                                _uploadingComposerPhoto ||
                                    _composerPhotos.length >= 6
                                ? null
                                : () async {
                                    setState(
                                      () => _uploadingComposerPhoto = true,
                                    );
                                    try {
                                      final url =
                                          await ImageService.pickAndUploadToR2();
                                      if (url != null &&
                                          url.isNotEmpty &&
                                          mounted) {
                                        setState(() {
                                          if (_composerPhotos.length < 6) {
                                            _composerPhotos.add(url);
                                          }
                                        });
                                      }
                                    } finally {
                                      if (mounted) {
                                        setState(
                                          () => _uploadingComposerPhoto = false,
                                        );
                                      }
                                    }
                                  },
                            icon: Icon(
                              _uploadingComposerPhoto
                                  ? Icons.hourglass_top
                                  : Icons.add_photo_alternate_outlined,
                              size: 16,
                            ),
                            label: Text(
                              _uploadingComposerPhoto
                                  ? 'Mengunggah...'
                                  : 'Foto (${_composerPhotos.length}/6)',
                              style: const TextStyle(fontSize: 11.5),
                            ),
                          ),
                        ],
                      ),
                      if (_composerPhotos.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (
                              var pIdx = 0;
                              pIdx < _composerPhotos.length;
                              pIdx++
                            )
                              Stack(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: Image.network(
                                      ClassicFase6Logic.resolveDisplayMediaUrl(
                                        _composerPhotos[pIdx],
                                      ),
                                      width: 52,
                                      height: 52,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) => const SizedBox(
                                        width: 52,
                                        height: 52,
                                        child: Icon(
                                          Icons.broken_image_outlined,
                                          color: Colors.white54,
                                        ),
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    top: 2,
                                    right: 2,
                                    child: GestureDetector(
                                      onTap: () => setState(
                                        () => _composerPhotos.removeAt(pIdx),
                                      ),
                                      child: Container(
                                        padding: const EdgeInsets.all(2),
                                        decoration: const BoxDecoration(
                                          color: Colors.black87,
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(
                                          Icons.close,
                                          size: 12,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                const SizedBox(height: 12),
                // Mode, Skin, Dark/Light & Split Slide Controls
                if (cur != null)
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final m in const [
                        ('chat', 'Chat & DM', 'imessage_glass'),
                        ('post', 'Post Medsos', 'twitter'),
                        ('narration', 'Narasi', 'paper'),
                        ('lockscreen', 'Lockscreen', 'ios_lockscreen'),
                        ('call', 'Call', 'ios_audio'),
                        ('image', 'Foto/Cover', 'upload_image'),
                      ])
                        ChoiceChip(
                          label: Text(m.$2),
                          selected: (cur['mode'] ?? 'chat') == m.$1,
                          onSelected: (_) {
                            final switched =
                                ClassicStudioLogic.switchPanelModeOrSkin(
                                  cur,
                                  mode: m.$1,
                                  skin: cur['mode'] == m.$1
                                      ? (cur['skin'] ?? m.$3).toString()
                                      : m.$3,
                                );
                            _patchSelected(switched);
                          },
                        ),
                      for (final meta in ClassicFase6Logic.modeMetas)
                        ChoiceChip(
                          label: Text(meta.shortLabel),
                          selected: (cur['mode'] ?? 'chat') == meta.id,
                          onSelected: (_) {
                            if (cur['mode'] == meta.id) return;
                            final starter =
                                ClassicFase6Logic.createStarterPanel(
                                  mode: meta.id,
                                  skin: meta.defaultSkin,
                                  cast: _cast,
                                  theme: (cur['theme'] ?? 'light').toString(),
                                  watermarkText: _watermarkCtrl.text,
                                  sortOrder: cur['sort_order'] is int
                                      ? cur['sort_order'] as int
                                      : _selectedIdx + 1,
                                );
                            _patchSelected({
                              'mode': starter['mode'],
                              'skin': starter['skin'],
                              'aspect_ratio': starter['aspect_ratio'],
                              'doc_json': starter['doc_json'],
                            });
                          },
                        ),
                      if (cur['mode'] != 'lockscreen')
                        Builder(
                          builder: (_) {
                            final curMode = (cur['mode'] ?? 'chat').toString();
                            final skinOptions =
                                ClassicFase6Logic.isFase6Mode(curMode)
                                ? ClassicFase6Logic.skinOptionsForMode(curMode)
                                : curMode == 'post'
                                ? ClassicStudioLogic.postSkins
                                : curMode == 'narration'
                                ? ClassicStudioLogic.narrationSkins
                                : curMode == 'call'
                                ? ClassicStudioLogic.callSkins
                                : curMode == 'image'
                                ? ClassicStudioLogic.imageSkins
                                : _chatSkins;
                            final curSkin = (cur['skin'] ?? '').toString();
                            final activeSkin =
                                skinOptions.any((s) => s['id'] == curSkin)
                                ? curSkin
                                : skinOptions.first['id']!;
                            return DropdownButton<String>(
                              value: activeSkin,
                              isExpanded: true,
                              dropdownColor: const Color(0xFF1C202B),
                              style: const TextStyle(color: Colors.white),
                              items: skinOptions
                                  .map(
                                    (s) => DropdownMenuItem(
                                      value: s['id'],
                                      child: Text(s['label']!),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) {
                                if (v != null) _patchSelected({'skin': v});
                              },
                            );
                          },
                        ),
                      ActionChip(
                        label: Text(
                          cur['theme'] == 'dark' ? 'Mode Gelap' : 'Mode Terang',
                        ),
                        onPressed: () => _patchSelected({
                          'theme': cur['theme'] == 'dark' ? 'light' : 'dark',
                        }),
                      ),
                      ActionChip(
                        avatar: const Icon(Icons.content_cut, size: 16),
                        label: const Text('Pindah ke Slide Baru'),
                        onPressed: _splitCurrentSlide,
                      ),
                      ActionChip(
                        avatar: const Icon(Icons.copy, size: 16),
                        label: const Text('Duplikasi Slide'),
                        onPressed: () {
                          final copy = ClassicStudioLogic.cloneMap(cur)
                            ..remove('panel_uid')
                            ..['client_uid'] = ClassicStudioLogic.makeUid('dup')
                            ..['needs_rerender'] = true;
                          final next = [..._panels];
                          next.insert(_selectedIdx + 1, copy);
                          _commitPanels(next);
                          setState(() => _selectedIdx = _selectedIdx + 1);
                        },
                      ),
                      if (_panels.length > 1)
                        ActionChip(
                          avatar: const Icon(Icons.delete_outline, size: 16),
                          label: const Text('Hapus Slide'),
                          onPressed: _confirmAndDeleteCurrentSlide,
                        ),
                      if (_selectedIdx > 0)
                        ActionChip(
                          avatar: const Icon(Icons.auto_fix_high, size: 16),
                          label: const Text('Clone Slide Sebelumnya'),
                          onPressed: () {
                            final prev = _panels[_selectedIdx - 1];
                            final prevDoc =
                                (prev['doc_json'] as Map?)
                                    ?.cast<String, dynamic>() ??
                                {};
                            final mergedDoc = ClassicStudioLogic.cloneMap(
                              (cur['doc_json'] as Map?)
                                      ?.cast<String, dynamic>() ??
                                  {},
                            );
                            if (prevDoc['statusBar'] != null) {
                              mergedDoc['statusBar'] = prevDoc['statusBar'];
                            }
                            _patchSelected({
                              'skin': prev['skin'],
                              'theme': prev['theme'],
                              'aspect_ratio': prev['aspect_ratio'],
                              'doc_json': mergedDoc,
                            });
                          },
                        ),
                    ],
                  ),
                const SizedBox(height: 10),
                if (cur != null)
                  Builder(
                    builder: (_) {
                      final doc =
                          (cur['doc_json'] as Map?)?.cast<String, dynamic>() ??
                          const {};
                      final sb =
                          (doc['statusBar'] as Map?)?.cast<String, dynamic>() ??
                          ClassicStudioLogic.statusBarPresets['malam_2115']!;
                      void patchSB(Map<String, dynamic> sbPatch) {
                        _patchSelectedDoc({
                          'statusBar': {...sb, ...sbPatch},
                        });
                      }

                      final isGroup = doc['isGroup'] == true;
                      final signalBars =
                          ((sb['signalBars'] as num?)?.toInt() ?? 4).clamp(
                            0,
                            4,
                          );
                      final network = (sb['network'] ?? 'Wi-Fi').toString();
                      final messageArea = (doc['messageArea'] ?? 'imessage')
                          .toString();
                      return Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.03),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.08),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Wrap(
                              spacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                const Text(
                                  'Rasio Episode & Status Bar',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12.5,
                                  ),
                                ),
                                TextButton(
                                  onPressed: () {
                                    final synced = [
                                      for (final p in _panels)
                                        {
                                          ...p,
                                          'needs_rerender': true,
                                          'doc_json': {
                                            ...((p['doc_json'] as Map?)
                                                    ?.cast<String, dynamic>() ??
                                                {}),
                                            'statusBar':
                                                Map<String, dynamic>.from(sb),
                                          },
                                        },
                                    ];
                                    _commitPanels(synced);
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Status bar (${sb['time'] ?? '21:15'}) disinkronkan ke seluruh slide.',
                                        ),
                                      ),
                                    );
                                  },
                                  child: const Text(
                                    'Sinkron Semua Slide',
                                    style: TextStyle(fontSize: 11.5),
                                  ),
                                ),
                              ],
                            ),
                            Row(
                              children: [
                                Expanded(
                                  child: DropdownButtonFormField<String>(
                                    initialValue: _aspectRatio,
                                    isExpanded: true,
                                    dropdownColor: const Color(0xFF1C202B),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                    ),
                                    decoration: const InputDecoration(
                                      labelText: 'Kunci Rasio Episode',
                                      labelStyle: TextStyle(
                                        color: Colors.white70,
                                      ),
                                      border: OutlineInputBorder(),
                                    ),
                                    items: [
                                      for (final entry
                                          in ClassicPanelTokens
                                              .aspectRatios
                                              .entries)
                                        DropdownMenuItem(
                                          value: entry.key,
                                          child: Text(entry.value.label),
                                        ),
                                    ],
                                    onChanged: (r) {
                                      if (r == null) return;
                                      setState(() => _aspectRatio = r);
                                      final locked = [
                                        for (final p in _panels)
                                          {
                                            ...p,
                                            'aspect_ratio': r,
                                            'needs_rerender': true,
                                          },
                                      ];
                                      _commitPanels(locked);
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'Rasio episode dikunci seragam ($r) ke semua slide.',
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: DropdownButtonFormField<String>(
                                    initialValue: messageArea == 'sms'
                                        ? 'sms'
                                        : 'imessage',
                                    isExpanded: true,
                                    dropdownColor: const Color(0xFF1C202B),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                    ),
                                    decoration: const InputDecoration(
                                      labelText: 'Area Pesan',
                                      labelStyle: TextStyle(
                                        color: Colors.white70,
                                      ),
                                      border: OutlineInputBorder(),
                                    ),
                                    items: const [
                                      DropdownMenuItem(
                                        value: 'imessage',
                                        child: Text('iMessage (Biru)'),
                                      ),
                                      DropdownMenuItem(
                                        value: 'sms',
                                        child: Text(
                                          'Text Message / SMS (Hijau)',
                                        ),
                                      ),
                                    ],
                                    onChanged: (v) {
                                      if (v != null) {
                                        _patchSelectedDoc({'messageArea': v});
                                      }
                                    },
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              children: [
                                for (final p in const [
                                  ('pagi_0941', '09:41'),
                                  ('malam_2115', '21:15'),
                                  ('tengah_malam_2359', '23:59'),
                                  ('lowbat_07', '01:42'),
                                ])
                                  ActionChip(
                                    label: Text(
                                      'Preset ${p.$2}',
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                    onPressed: () {
                                      final preset = Map<String, dynamic>.from(
                                        ClassicStudioLogic.statusBarPresets[p
                                            .$1]!,
                                      );
                                      _sbTimeCtrl.text =
                                          (preset['time'] ?? '21:15')
                                              .toString();
                                      _sbCarrierCtrl.text =
                                          (preset['carrier'] ?? '').toString();
                                      _sbBatteryCtrl.text =
                                          ((preset['battery'] as num?)
                                                      ?.toInt() ??
                                                  80)
                                              .toString();
                                      patchSB(preset);
                                    },
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _sbTimeCtrl,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                    ),
                                    decoration: const InputDecoration(
                                      labelText: 'Jam (21:47)',
                                      labelStyle: TextStyle(
                                        color: Colors.white70,
                                      ),
                                      border: OutlineInputBorder(),
                                    ),
                                    onChanged: (v) => patchSB({
                                      'time': v.trim().isEmpty
                                          ? '21:15'
                                          : v.trim(),
                                    }),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: TextField(
                                    controller: _sbCarrierCtrl,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                    ),
                                    decoration: const InputDecoration(
                                      labelText: 'Operator',
                                      labelStyle: TextStyle(
                                        color: Colors.white70,
                                      ),
                                      border: OutlineInputBorder(),
                                    ),
                                    onChanged: (v) => patchSB({'carrier': v}),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                SizedBox(
                                  width: 78,
                                  child: TextField(
                                    controller: _sbBatteryCtrl,
                                    keyboardType: TextInputType.number,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                    ),
                                    decoration: const InputDecoration(
                                      labelText: 'Bat %',
                                      labelStyle: TextStyle(
                                        color: Colors.white70,
                                      ),
                                      border: OutlineInputBorder(),
                                    ),
                                    onChanged: (v) {
                                      final n = (int.tryParse(v) ?? 80).clamp(
                                        0,
                                        100,
                                      );
                                      patchSB({'battery': n});
                                    },
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: DropdownButtonFormField<String>(
                                    initialValue:
                                        network == '5G' ||
                                            network == 'LTE' ||
                                            network == 'Wi-Fi'
                                        ? network
                                        : 'Wi-Fi',
                                    isExpanded: true,
                                    dropdownColor: const Color(0xFF1C202B),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                    ),
                                    decoration: const InputDecoration(
                                      labelText: 'Jaringan',
                                      labelStyle: TextStyle(
                                        color: Colors.white70,
                                      ),
                                      border: OutlineInputBorder(),
                                    ),
                                    items: const [
                                      DropdownMenuItem(
                                        value: '5G',
                                        child: Text('5G'),
                                      ),
                                      DropdownMenuItem(
                                        value: 'LTE',
                                        child: Text('LTE / 4G'),
                                      ),
                                      DropdownMenuItem(
                                        value: 'Wi-Fi',
                                        child: Text('Wi-Fi'),
                                      ),
                                    ],
                                    onChanged: (v) {
                                      if (v != null) patchSB({'network': v});
                                    },
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: DropdownButtonFormField<int>(
                                    initialValue: signalBars,
                                    isExpanded: true,
                                    dropdownColor: const Color(0xFF1C202B),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                    ),
                                    decoration: const InputDecoration(
                                      labelText: 'Sinyal',
                                      labelStyle: TextStyle(
                                        color: Colors.white70,
                                      ),
                                      border: OutlineInputBorder(),
                                    ),
                                    items: const [
                                      DropdownMenuItem(
                                        value: 4,
                                        child: Text('Sinyal 4/4'),
                                      ),
                                      DropdownMenuItem(
                                        value: 3,
                                        child: Text('Sinyal 3/4'),
                                      ),
                                      DropdownMenuItem(
                                        value: 2,
                                        child: Text('Sinyal 2/4'),
                                      ),
                                      DropdownMenuItem(
                                        value: 1,
                                        child: Text('Sinyal 1/4'),
                                      ),
                                      DropdownMenuItem(
                                        value: 0,
                                        child: Text('Tanpa Sinyal'),
                                      ),
                                    ],
                                    onChanged: (v) {
                                      if (v != null) patchSB({'signalBars': v});
                                    },
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 8,
                              children: [
                                FilterChip(
                                  label: const Text(
                                    'Tampil % Baterai',
                                    style: TextStyle(fontSize: 11),
                                  ),
                                  selected: sb['showBatteryPercent'] != false,
                                  onSelected: (v) =>
                                      patchSB({'showBatteryPercent': v}),
                                ),
                                FilterChip(
                                  label: const Text(
                                    'Mode Pesawat',
                                    style: TextStyle(fontSize: 11),
                                  ),
                                  selected: sb['airplaneMode'] == true,
                                  onSelected: (v) =>
                                      patchSB({'airplaneMode': v}),
                                ),
                                FilterChip(
                                  label: const Text(
                                    'Bluetooth',
                                    style: TextStyle(fontSize: 11),
                                  ),
                                  selected: sb['bluetooth'] == true,
                                  onSelected: (v) => patchSB({'bluetooth': v}),
                                ),
                                FilterChip(
                                  label: const Text(
                                    'Mode Grup Chat',
                                    style: TextStyle(fontSize: 11),
                                  ),
                                  selected: isGroup,
                                  onSelected: (v) => _patchSelectedDoc({
                                    'isGroup': v,
                                    if (v &&
                                        (doc['groupName'] ?? '')
                                            .toString()
                                            .trim()
                                            .isEmpty)
                                      'groupName': 'Grup Chat',
                                  }),
                                ),
                              ],
                            ),
                            if (isGroup) ...[
                              const SizedBox(height: 8),
                              TextField(
                                controller: _groupNameCtrl,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                ),
                                decoration: const InputDecoration(
                                  labelText: 'Nama Grup Chat',
                                  labelStyle: TextStyle(color: Colors.white70),
                                  border: OutlineInputBorder(),
                                ),
                                onChanged: (v) => _patchSelectedDoc({
                                  'groupName': v.trim().isEmpty
                                      ? 'Grup Chat'
                                      : v,
                                }),
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
                const SizedBox(height: 10),
                TextField(
                  controller: _watermarkCtrl,
                  maxLength: 48,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: const InputDecoration(
                    labelText: 'Watermark Slide',
                    labelStyle: TextStyle(color: Colors.white70),
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Template Panel Seri (${_panelTemplates.length}/${ClassicFase6Logic.maxSeriesTemplates})',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    if (cur != null)
                      ActionChip(
                        avatar: const Icon(
                          Icons.bookmark_add_outlined,
                          size: 16,
                        ),
                        label: const Text('Simpan Slide ke Template'),
                        onPressed: _saveCurrentAsTemplate,
                      ),
                  ],
                ),
                if (_panelTemplates.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final tpl in _panelTemplates)
                        InputChip(
                          label: Text('${tpl['name']} (${tpl['skin']})'),
                          onPressed: () => _applyTemplate(tpl),
                          onDeleted: () =>
                              _deleteTemplate(tpl['id']?.toString() ?? ''),
                        ),
                    ],
                  ),
                ],
              ],
            ),
    );
  }
}

class _SaveTemplateDialog extends StatefulWidget {
  const _SaveTemplateDialog({required this.defaultName});

  final String defaultName;

  @override
  State<_SaveTemplateDialog> createState() => _SaveTemplateDialogState();
}

class _SaveTemplateDialogState extends State<_SaveTemplateDialog> {
  late final TextEditingController _ctrl = TextEditingController(
    text: widget.defaultName,
  );

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF181B26),
      title: const Text(
        'Simpan ke Template Seri',
        style: TextStyle(color: Colors.white, fontSize: 16),
      ),
      content: TextField(
        controller: _ctrl,
        maxLength: 48,
        autofocus: true,
        style: const TextStyle(color: Colors.white),
        decoration: const InputDecoration(
          labelText: 'Nama Template',
          labelStyle: TextStyle(color: Colors.white70),
          border: OutlineInputBorder(),
        ),
        onSubmitted: (_) => Navigator.pop(context, _ctrl.text.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _ctrl.text.trim()),
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}
