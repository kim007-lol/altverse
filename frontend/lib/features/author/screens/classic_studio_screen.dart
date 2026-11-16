import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/services/api_service.dart';
import '../../../core/utils/user_message.dart';
import '../studio/classic_capture_engine.dart';
import '../studio/classic_fase3_editor_panel.dart';
import '../studio/classic_fase4_editor_panel.dart';
import '../studio/classic_fase6_editor_panel.dart';
import '../studio/classic_fase6_logic.dart';
import '../studio/classic_panel_tokens.dart';
import '../studio/classic_post_editor_panel.dart';
import '../studio/classic_qc_carousel_sheet.dart';
import '../studio/classic_slide_canvas.dart';
import '../studio/classic_studio_logic.dart';
import '../studio/classic_studio_sheets.dart';

class ClassicStudioScreen extends StatefulWidget {
  final int seriesId;
  final int episodeId;
  final String episodeTitle;
  final dynamic initialAuScript;
  final dynamic initialCharacters;

  const ClassicStudioScreen({
    super.key,
    required this.seriesId,
    required this.episodeId,
    required this.episodeTitle,
    this.initialAuScript,
    this.initialCharacters,
  });

  @override
  State<ClassicStudioScreen> createState() => _ClassicStudioScreenState();
}

class _ClassicStudioScreenState extends State<ClassicStudioScreen> {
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
  final TextEditingController _watermarkCtrl =
      TextEditingController(text: ClassicPanelTokens.defaultWatermark);

  List<ClassicCastMember> _cast = [];
  ClassicUndoStack<List<Map<String, dynamic>>> _history =
      ClassicUndoStack(const [], maxSteps: 25);

  int _selectedIdx = 0;
  String _aspectRatio = '4:5';
  String _activeSpeakerKey = 'me';
  String _msgKind = 'text';
  bool _loading = true;
  bool _saving = false;
  bool _isPreviewMode = false;
  String? _renderProgress;
  Set<String> _knownServerUids = {};
  Map<String, dynamic> _classicSettings = const {};
  List<Map<String, dynamic>> _panelTemplates = const [];
  bool _exportingZip = false;

  List<Map<String, dynamic>> get _panels => _history.present;

  Map<String, dynamic>? get _selectedPanel =>
      _panels.isNotEmpty && _selectedIdx < _panels.length
          ? _panels[_selectedIdx]
          : null;

  @override
  void initState() {
    super.initState();
    _hydrateInitialSync();
    _loadStudio();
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
    super.dispose();
  }

  void _commitPanels(List<Map<String, dynamic>> next) {
    final normalized = [
      for (var i = 0; i < next.length; i++)
        {...ClassicStudioLogic.cloneMap(next[i]), 'sort_order': i + 1}
    ];
    setState(() => _history = _history.push(normalized));
  }

  Future<void> _loadStudio() async {
    if (_panels.isEmpty) {
      setState(() => _loading = true);
    }
    try {
      final res = await ApiService.get(
        ApiEndpoints.authorEpisodeClassicStudio(widget.episodeId),
        forceRefresh: true,
      );
      if (res.success && res.data is Map<String, dynamic>) {
        final data = res.data as Map<String, dynamic>;
        final ratio = (data['classic_aspect_ratio'] ?? '4:5').toString();
        final settings = (data['classic_settings'] as Map?)?.cast<String, dynamic>() ?? {};
        final wm = ClassicPanelTokens.clampWatermarkText(
          settings['watermark_text']?.toString(),
        );
        final templates = ClassicFase6Logic.extractTemplatesFromSettings(settings);
        final rawChars = (data['characters'] as List?) ?? const [];
        final parsedChars = rawChars
            .whereType<Map>()
            .map((e) => ClassicCastMember.fromJson(e.cast<String, dynamic>()))
            .toList();
        final rawPanels = (data['panels'] as List?) ?? const [];
        final parsedPanels = rawPanels
            .whereType<Map>()
            .map((e) => ClassicStudioLogic.fromServerPanel(
                  e.cast<String, dynamic>(),
                  fallbackRatio: ratio,
                ))
            .toList();

        if (parsedPanels.isNotEmpty) {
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
          return;
        }
        _classicSettings = Map<String, dynamic>.from(settings);
        _panelTemplates = templates;
        _cast = parsedChars;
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
    final initialPanels = migrated.isNotEmpty
        ? migrated
        : (_panels.isNotEmpty ? _panels : [_makeStarterPanel()]);
    if (!mounted) return;
    setState(() {
      if (_cast.isNotEmpty && _activeSpeakerKey == 'me') {
        _activeSpeakerKey = _cast.first.charKey;
      }
      _history = ClassicUndoStack(initialPanels, maxSteps: 25);
      _loading = false;
    });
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
    final firstName = _cast.isNotEmpty ? _cast.first.displayName : 'Haechan';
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
        'statusBar': ClassicStudioLogic.statusBarPresets['malam_2115']!,
        'watermarkText': ClassicPanelTokens.clampWatermarkText(_watermarkCtrl.text),
        'messages': [
          {
            'id': ClassicStudioLogic.makeUid('m'),
            'kind': 'text',
            'senderId': firstKey,
            'sender': firstName,
            'text': 'Kamu masih nunggu di sana?',
            'time': '21:14',
            'isMe': false,
          },
          {
            'id': ClassicStudioLogic.makeUid('m'),
            'kind': 'text',
            'senderId': 'me',
            'sender': 'Kamu',
            'text': 'Masih kok, buruan ke sini.',
            'time': '21:15',
            'isMe': true,
            'status': 'read',
          },
        ],
      },
    };
  }

  void _patchSelected(Map<String, dynamic> patch) {
    final cur = _selectedPanel;
    if (cur == null) return;
    final next = [
      for (var i = 0; i < _panels.length; i++)
        i == _selectedIdx ? {..._panels[i], ...patch, 'needs_rerender': true} : _panels[i]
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
    if (text.isEmpty && _msgKind == 'text') return;
    final doc = (cur['doc_json'] as Map?)?.cast<String, dynamic>() ?? {};
    final msgs = ((doc['messages'] as List?) ?? const [])
        .whereType<Map>()
        .map((m) => m.cast<String, dynamic>())
        .toList();
    if (msgs.length >= 40) return;

    final isMe = _activeSpeakerKey == 'me';
    final speaker = _cast.where((c) => c.charKey == _activeSpeakerKey).firstOrNull;
    msgs.add({
      'id': ClassicStudioLogic.makeUid('m'),
      'kind': _msgKind,
      'senderId': isMe ? 'me' : _activeSpeakerKey,
      'sender': isMe ? 'Kamu' : (speaker?.displayName ?? 'Karakter'),
      'text': _msgKind == 'typing' ? '...' : text,
      'time': '21:15',
      'isMe': isMe,
      'status': 'read',
    });

    _patchSelectedDoc({
      if (!isMe && speaker != null) 'contactId': speaker.charKey,
      'messages': msgs,
    });
    _msgCtrl.clear();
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
    final updatedText = await showClassicEditMessageSheet(
      context,
      blockNumber: msgIdx + 1,
      initialText: msgs[msgIdx]['text']?.toString() ?? '',
    );
    if (updatedText == null || updatedText.isEmpty) return;
    msgs[msgIdx] = {...msgs[msgIdx], 'text': updatedText, 'edited': true};
    _patchSelectedDoc({'messages': msgs});
  }

  void _splitCurrentSlide() {
    final cur = _selectedPanel;
    if (cur == null) return;
    final doc = (cur['doc_json'] as Map?)?.cast<String, dynamic>() ?? {};
    final msgs = (doc['messages'] as List?) ?? const [];
    if (msgs.length < 2) return;
    final split = ClassicStudioLogic.splitMessagesToNewSlide(
      cur,
      (msgs.length / 2).ceil(),
      carryLastContext: true,
    );
    final next = ClassicStudioLogic.cloneMap({'list': _panels})['list'] as List;
    final list = next.whereType<Map>().map((e) => e.cast<String, dynamic>()).toList();
    list[_selectedIdx] = split.currentUpdated;
    list.insert(_selectedIdx + 1, split.nextSlide);
    _commitPanels(list);
    setState(() => _selectedIdx = _selectedIdx + 1);
  }

  Future<void> _addOrEditCharacter({ClassicCastMember? existing}) async {
    final result = await showClassicCastEditorSheet(context, existing: existing);
    if (result == null) return;
    final payload = {
      'char_key': result.charKey,
      'display_name': result.displayName,
      'handle': result.handle,
      'avatar_color': result.avatarColor,
      'role_color': result.roleColor,
      'verified_tier': result.verifiedTier,
      'sort_order': _cast.length,
    };
    if (existing == null) {
      await ApiService.post(
        ApiEndpoints.authorClassicCharacters(widget.seriesId),
        body: payload,
      );
      setState(() {
        _cast = [..._cast, result];
        _activeSpeakerKey = result.charKey;
      });
    } else {
      await ApiService.put(
        ApiEndpoints.authorClassicCharacterUpdate(widget.seriesId, existing.charKey),
        body: payload,
      );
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

  Future<bool> _syncAndRenderDirty() async {
    if (_saving) return false;
    setState(() => _saving = true);
    try {
      final mergedSettings = <String, dynamic>{
        ..._classicSettings,
        'watermark_text':
            ClassicPanelTokens.clampWatermarkText(_watermarkCtrl.text),
        'panel_templates': _panelTemplates,
      };
      _classicSettings = mergedSettings;
      await ApiService.put(
        ApiEndpoints.authorEpisodeClassicSettings(widget.episodeId),
        body: {
          'classic_aspect_ratio': _aspectRatio,
          'classic_settings': mergedSettings,
        },
      );

      final savedList = <Map<String, dynamic>>[];
      for (final panel in _panels) {
        final doc = ClassicStudioLogic.cloneMap(
          (panel['doc_json'] as Map?)?.cast<String, dynamic>() ?? {},
        )
          ..['theme'] = panel['theme'] ?? 'light'
          ..['aspectRatio'] = panel['aspect_ratio'] ?? _aspectRatio
          ..['watermarkText'] =
              ClassicPanelTokens.clampWatermarkText(_watermarkCtrl.text);

        final body = {
          'mode': panel['mode'] ?? 'chat',
          'skin': panel['skin'] ?? 'imessage_glass',
          'source_kind': panel['source_kind'] ?? 'studio',
          'doc_json': doc,
        };
        final rawUid = panel['panel_uid']?.toString() ?? '';
        final pUid = _knownServerUids.contains(rawUid) ? rawUid : '';
        final res = pUid.isNotEmpty
            ? await ApiService.put(ApiEndpoints.authorClassicPanel(pUid), body: body)
            : await ApiService.post(
                ApiEndpoints.authorEpisodeClassicPanels(widget.episodeId),
                body: body,
              );
        if (!res.success || res.data is! Map || res.data['panel'] is! Map) {
          if (mounted) {
            ScaffoldMessenger.of(context)
                .showSnackBar(SnackBar(content: Text(userMessage(res))));
          }
          return false;
        }
        final serverPanel = ClassicStudioLogic.fromServerPanel(
          (res.data['panel'] as Map).cast<String, dynamic>(),
          fallbackRatio: _aspectRatio,
        );
        savedList.add({...panel, ...serverPanel, 'doc_json': doc});
      }

      final aliveUids = savedList
          .map((e) => e['panel_uid']?.toString() ?? '')
          .where((u) => u.isNotEmpty)
          .toSet();
      for (final oldUid in _knownServerUids) {
        if (!aliveUids.contains(oldUid)) {
          await ApiService.delete(ApiEndpoints.authorClassicPanel(oldUid));
        }
      }
      _knownServerUids = aliveUids;

      final uids = savedList
          .map((e) => e['panel_uid']?.toString() ?? '')
          .where((u) => u.isNotEmpty)
          .toList();
      if (uids.length == savedList.length && uids.isNotEmpty) {
        await ApiService.patch(
          ApiEndpoints.authorEpisodeClassicPanelsReorder(widget.episodeId),
          body: {'panel_uids': uids},
        );
      }

      final dirty = ClassicStudioLogic.findDirtyPanels(savedList);
      for (var i = 0; i < dirty.length; i++) {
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
            aspectRatio: (panel['aspect_ratio'] ?? _aspectRatio).toString(),
            watermarkText: _watermarkCtrl.text,
            cast: _cast,
            docJson: (panel['doc_json'] as Map).cast<String, dynamic>(),
          ),
          context: context,
          aspectRatio: (panel['aspect_ratio'] ?? _aspectRatio).toString(),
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
          if (upRes.success && upRes.data is Map && upRes.data['panel'] is Map) {
            final synced = ClassicStudioLogic.fromServerPanel(
              (upRes.data['panel'] as Map).cast<String, dynamic>(),
              fallbackRatio: _aspectRatio,
            );
            final idx = savedList.indexWhere((e) => e['panel_uid'] == pUid);
            if (idx >= 0) {
              savedList[idx] = {...savedList[idx], ...synced, 'needs_rerender': false};
            }
          }
        } finally {
          if (await tmp.exists()) await tmp.delete();
        }
      }

      _commitPanels(savedList);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              dirty.isEmpty
                  ? 'Semua slide sinkron!'
                  : '${dirty.length} slide 1080px berhasil dirender & disimpan!',
            ),
            backgroundColor: Colors.green,
          ),
        );
      }
      return true;
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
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
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(userMessage(res))));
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

  Future<void> _persistClassicSettings() async {
    final merged = <String, dynamic>{
      ..._classicSettings,
      'watermark_text':
          ClassicPanelTokens.clampWatermarkText(_watermarkCtrl.text),
      'panel_templates': _panelTemplates,
    };
    _classicSettings = merged;
    await ApiService.put(
      ApiEndpoints.authorEpisodeClassicSettings(widget.episodeId),
      body: {
        'classic_aspect_ratio': _aspectRatio,
        'classic_settings': merged,
      },
    );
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
    setState(() {
      _classicSettings = updatedSettings;
      _panelTemplates =
          ClassicFase6Logic.extractTemplatesFromSettings(updatedSettings);
    });
    await _persistClassicSettings();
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
    final updatedSettings = ClassicFase6Logic.deleteTemplateFromSettings(
      {..._classicSettings, 'panel_templates': _panelTemplates},
      id,
    );
    setState(() {
      _classicSettings = updatedSettings;
      _panelTemplates =
          ClassicFase6Logic.extractTemplatesFromSettings(updatedSettings);
    });
    await _persistClassicSettings();
  }

  void _convertLegacyScriptManual() {
    final converted = _tryMigrateLegacyScript(widget.initialAuScript);
    if (converted.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tidak ada blok naskah lama yang terbaca.')),
      );
      return;
    }
    final next = [..._panels, ...converted];
    _commitPanels(next);
    setState(() => _selectedIdx = next.length - converted.length);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${converted.length} panel dari naskah lama ditambahkan.'),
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
          () => _renderProgress =
              'Promo ZIP (${i + 1}/${_panels.length})...',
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
                (panel['doc_json'] as Map?)?.cast<String, dynamic>() ?? const {},
          ),
          context: context,
          aspectRatio: ratio,
        );
        slides.add(ClassicPromoSlideBytes(
          index: i + 1,
          mimeType: captured.mimeType,
          bytes: Uint8List.fromList(captured.bytes),
        ));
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

  @override
  Widget build(BuildContext context) {
    final cur = _selectedPanel;
    return Scaffold(
      backgroundColor: const Color(0xFF0D0F14),
      appBar: AppBar(
        backgroundColor: const Color(0xFF12151E),
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.episodeTitle, style: const TextStyle(fontSize: 15)),
            Text(
              _renderProgress ??
                  '${_panels.length} slide · ${ClassicStudioLogic.findDirtyPanels(_panels).length} belum render',
              style: const TextStyle(fontSize: 11, color: Colors.white70),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed:
                _history.past.isEmpty ? null : () => setState(() => _history = _history.undo()),
            icon: const Icon(Icons.undo_rounded),
          ),
          IconButton(
            onPressed:
                _history.future.isEmpty ? null : () => setState(() => _history = _history.redo()),
            icon: const Icon(Icons.redo_rounded),
          ),
          IconButton(
            onPressed: _openOutlineQuickPaste,
            icon: const Icon(Icons.assignment_outlined),
            tooltip: 'Quick Paste Outline',
          ),
          IconButton(
            onPressed: _panels.isEmpty
                ? null
                : () {
                    showDialog<void>(
                      context: context,
                      builder: (ctx) => Dialog.fullscreen(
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
                  },
            icon: const Icon(Icons.view_carousel_rounded),
            tooltip: 'QC Carousel Pembaca',
          ),
          IconButton(
            onPressed: () => setState(() => _isPreviewMode = !_isPreviewMode),
            icon: Icon(
              _isPreviewMode ? Icons.edit_outlined : Icons.visibility_outlined,
            ),
            tooltip: 'Pratinjau Pembaca',
          ),
          TextButton(
            onPressed: _saving ? null : _syncAndRenderDirty,
            child: Text(_saving ? '...' : 'Simpan'),
          ),
          TextButton(
            onPressed: _saving ? null : _publishEpisode,
            child: const Text('Publish'),
          ),
          PopupMenuButton<String>(
            tooltip: 'Menu Lanjutan',
            onSelected: (val) {
              if (val == 'promo_zip') {
                _exportPromoPackZip();
              } else if (val == 'convert_legacy') {
                _convertLegacyScriptManual();
              }
            },
            itemBuilder: (_) => [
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
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(14),
              children: [
                // Slide Strip
                SizedBox(
                  height: 44,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _panels.length + 7 + ClassicFase6Logic.modeMetas.length,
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
                            final postPanel = ClassicStudioLogic.createStarterPostPanel(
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
                            final narPanel = ClassicStudioLogic.createStarterNarrationPanel(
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
                          avatar: const Icon(Icons.lock_clock_outlined, size: 16),
                          label: const Text('Lockscreen'),
                          onPressed: () {
                            final lockPanel = ClassicStudioLogic.createStarterLockscreenPanel(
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
                            final callPanel = ClassicStudioLogic.createStarterCallPanel(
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
                            final covPanel = ClassicStudioLogic.createStarterCoverPanel(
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
                          avatar: const Icon(Icons.photo_library_outlined, size: 16),
                          label: const Text('Foto'),
                          onPressed: () {
                            final imgPanel = ClassicStudioLogic.createStarterImagePanel(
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
                      if (f6Idx >= 0 && f6Idx < ClassicFase6Logic.modeMetas.length) {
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
                        label: Text('Slide ${idx + 1}'),
                        selected: active,
                        onSelected: (_) => setState(() => _selectedIdx = idx),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 12),
                // Live Preview (tap dialog in edit mode to open Edit Blok sheet)
                if (cur != null)
                  Center(
                    child: FittedBox(
                      child: GestureDetector(
                        onTap: _isPreviewMode ||
                                (cur['mode'] != null && cur['mode'] != 'chat')
                            ? null
                            : () {
                                final doc = (cur['doc_json'] as Map?)
                                        ?.cast<String, dynamic>() ??
                                    {};
                                final msgs = (doc['messages'] as List?) ?? const [];
                                if (msgs.isNotEmpty) {
                                  _openEditMessageSheet(0);
                                }
                              },
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(24),
                          child: ClassicSlideCanvas(
                            mode: (cur['mode'] ?? 'chat').toString(),
                            skin: (cur['skin'] ?? 'imessage_glass').toString(),
                            theme: (cur['theme'] ?? 'light').toString(),
                            aspectRatio:
                                (cur['aspect_ratio'] ?? _aspectRatio).toString(),
                            watermarkText: _watermarkCtrl.text,
                            slideNumber: _selectedIdx + 1,
                            cast: _cast,
                            docJson:
                                (cur['doc_json'] as Map).cast<String, dynamic>(),
                          ),
                        ),
                      ),
                    ),
                  ),
                if (!_isPreviewMode && cur != null) ...[
                  const SizedBox(height: 10),
                  if (cur['mode'] != 'post')
                    for (var mIdx = 0;
                        mIdx <
                            (((cur['doc_json'] as Map?)?['messages'] as List?)
                                    ?.length ??
                                0);
                        mIdx++)
                      ListTile(
                        dense: true,
                        tileColor: Colors.white.withValues(alpha: 0.04),
                        title: Text(
                          '#${mIdx + 1} · ${((((cur['doc_json'] as Map)['messages'] as List)[mIdx] as Map)['text'] ?? '').toString()}',
                          style: const TextStyle(color: Colors.white, fontSize: 13),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: const Icon(Icons.edit_outlined, size: 16, color: Colors.white60),
                        onTap: () => _openEditMessageSheet(mIdx),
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
                        onSelected: (_) => setState(() => _activeSpeakerKey = 'me'),
                      ),
                    for (final c in _cast)
                      InputChip(
                        label: Text(c.displayName),
                        selected: cur?['mode'] == 'post' || cur?['mode'] == 'call'
                            ? ((cur?['doc_json'] as Map?)?['contactId'] ?? '') ==
                                c.charKey
                            : _activeSpeakerKey == c.charKey,
                        onSelected: (_) {
                          setState(() => _activeSpeakerKey = c.charKey);
                          if (cur?['mode'] == 'post' || cur?['mode'] == 'call') {
                            _patchSelectedDoc({'contactId': c.charKey});
                          }
                        },
                        onPressed: () {
                          setState(() => _activeSpeakerKey = c.charKey);
                          if (cur?['mode'] == 'post' || cur?['mode'] == 'call') {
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
                        (cur['panel_uid'] ?? cur['client_uid'] ?? '$_selectedIdx')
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
                        (cur['panel_uid'] ?? cur['client_uid'] ?? '$_selectedIdx')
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
                        (cur['panel_uid'] ?? cur['client_uid'] ?? '$_selectedIdx')
                            .toString(),
                    panel: cur,
                    onPatchDoc: _patchSelectedDoc,
                    onPanelsAdded: (added) {
                      final mapped = added
                          .map((raw) => ClassicStudioLogic.fromServerPanel(
                                raw,
                                fallbackRatio: _aspectRatio,
                              ))
                          .toList();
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
                else
                  Row(
                    children: [
                      DropdownButton<String>(
                        value: _msgKind,
                        dropdownColor: const Color(0xFF1C202B),
                        style: const TextStyle(color: Colors.white, fontSize: 12),
                        items: const [
                          DropdownMenuItem(value: 'text', child: Text('Teks')),
                          DropdownMenuItem(
                              value: 'separator', child: Text('Pemisah')),
                          DropdownMenuItem(value: 'voice', child: Text('Voice')),
                          DropdownMenuItem(
                              value: 'typing', child: Text('Ketik...')),
                          DropdownMenuItem(
                              value: 'call_pill', child: Text('Panggilan')),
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
                        onPressed: _addMessage,
                        icon: const Icon(Icons.send_rounded),
                      ),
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
                            final starter = ClassicFase6Logic.createStarterPanel(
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
                            final skinOptions = ClassicFase6Logic.isFase6Mode(curMode)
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
                              dropdownColor: const Color(0xFF1C202B),
                              style: const TextStyle(color: Colors.white),
                              items: skinOptions
                                  .map((s) => DropdownMenuItem(
                                        value: s['id'],
                                        child: Text(s['label']!),
                                      ))
                                  .toList(),
                              onChanged: (v) {
                                if (v != null) _patchSelected({'skin': v});
                              },
                            );
                          },
                        ),
                      ActionChip(
                        label: Text(
                            cur['theme'] == 'dark' ? 'Mode Gelap' : 'Mode Terang'),
                        onPressed: () => _patchSelected({
                          'theme': cur['theme'] == 'dark' ? 'light' : 'dark',
                        }),
                      ),
                      ActionChip(
                        avatar: const Icon(Icons.content_cut, size: 16),
                        label: const Text('Potong -> Slide Baru'),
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
                          onPressed: () {
                            final next = [
                              for (var i = 0; i < _panels.length; i++)
                                if (i != _selectedIdx) _panels[i],
                            ];
                            _commitPanels(next);
                            setState(() {
                              _selectedIdx =
                                  _selectedIdx.clamp(0, next.length - 1);
                            });
                          },
                        ),
                      if (_selectedIdx > 0)
                        ActionChip(
                          avatar: const Icon(Icons.auto_fix_high, size: 16),
                          label: const Text('Clone Slide Sebelumnya'),
                          onPressed: () {
                            final prev = _panels[_selectedIdx - 1];
                            final prevDoc = (prev['doc_json'] as Map?)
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
                        avatar: const Icon(Icons.bookmark_add_outlined, size: 16),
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
  late final TextEditingController _ctrl =
      TextEditingController(text: widget.defaultName);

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
