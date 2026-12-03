import 'dart:async';
import 'dart:convert';
import '../widgets/episode_music_picker.dart';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../../core/services/auth_provider.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/image_service.dart';
import '../../../core/utils/user_message.dart';
import '../../reader/widgets/modern_phone_player.dart';
import '../studio/classic_autosplit.dart';
import '../studio/classic_backup_restore_sheet.dart';
import '../studio/classic_capture_engine.dart';
import '../studio/classic_chat_appearance_sheet.dart';
import '../studio/classic_dating_editor_panel.dart';
import '../studio/classic_dating_logic.dart';
import '../studio/classic_deretan_slide_view.dart';
import '../studio/classic_emoji_text.dart';
import '../studio/classic_fase3_ecosystem_logic.dart';
import '../studio/classic_fase3_editor_panel.dart';
import '../studio/classic_fase4_editor_panel.dart';
import '../studio/classic_fase6_editor_panel.dart';
import '../studio/classic_fase6_logic.dart';
import '../studio/classic_local_draft.dart';
import '../studio/classic_profil_pov_view.dart';
import '../studio/classic_scene_outline_panel.dart';
import '../studio/classic_search_editor_panel.dart';
import '../studio/classic_search_logic.dart';
import '../studio/classic_slide_picker_sheet.dart';
import '../widgets/ai_story_partner_sheet.dart';
import '../widgets/unified_cast_import_sheet.dart';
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
  final String? seriesTitle;
  final num? episodeNumber;
  final String? seriesSynopsis;
  final String? shareUrl;
  final dynamic initialAuScript;
  final dynamic initialCharacters;
  final ClassicLocalDraft? playgroundDraft;

  const ClassicStudioScreen({
    super.key,
    required this.seriesId,
    required this.episodeId,
    required this.episodeTitle,
    this.seriesTitle,
    this.episodeNumber,
    this.seriesSynopsis,
    this.shareUrl,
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
  String? get seriesTitle => screen.seriesTitle;
  num? get episodeNumber => screen.episodeNumber;
  String? get seriesSynopsis => screen.seriesSynopsis;
  String? get shareUrl => screen.shareUrl;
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
    {'id': 'x_dm', 'label': 'X DM'},
    {'id': 'bumble_chat', 'label': 'Bumble Chat'},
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
  Map<String, dynamic>? _composerStoryReply;
  bool _uploadingComposerPhoto = false;
  bool _loading = true;
  bool _saving = false;
  bool _lastSaveFailed = false;
  bool _isPreviewMode = false;
  String? _renderProgress;
  Set<String> _knownServerUids = {};
  Map<String, String> _panelErrors = {};
  Map<String, dynamic> _classicSettings = const {};
  List<Map<String, dynamic>> _panelTemplates = const [];
  bool _exportingZip = false;
  bool _exportCancelled = false;
  int _exportCurrent = 0;
  int _exportTotal = 0;
  bool _isAuthorPro = false;
  int _activeStudioTab = 2; // 0: 1. Profil & POV, 1: 2. Tulis Cepat, 2: 3. Editor, 3: 4. Deretan
  int _targetSlides = 20;
  bool _autoSplitEnabled = true;
  String _carryOverMode = 'repeat_last';
  bool _isMovingOverflow = false;
  int? _pendingNarrationCursor;
  final TextEditingController _quickScriptCtrl = TextEditingController();
  String _quickScriptSkin = 'whatsapp';
  Timer? _outlineSaveDebounce;
  bool _savingOutline = false;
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

  String get _defaultWaWallpaperUrl => ClassicFase6Logic.sanitizeMediaUrl(
    _classicSettings['default_wa_wallpaper_url'],
  );

  String get _emojiStyle =>
      normalizeClassicEmojiStyle(_classicSettings['emoji_style']);

  List<ClassicOutlineItem> get _outlineItems =>
      normalizeOutlineItems(_classicSettings['outline_items']);

  void _onOutlineItemsChanged(List<ClassicOutlineItem> nextItems) {
    final serialized = nextItems.map((e) => e.toJson()).toList();
    final mergedSettings = <String, dynamic>{
      ..._classicSettings,
      'outline_items': serialized,
      'watermark_text': ClassicPanelTokens.clampWatermarkText(
        _watermarkCtrl.text,
      ),
      'target_slides': _targetSlides,
      'auto_split_enabled': _autoSplitEnabled,
      'auto_split_carry_over': _carryOverMode,
      'panel_templates': _panelTemplates,
      'default_wa_wallpaper_url': _defaultWaWallpaperUrl,
      'emoji_style': _emojiStyle,
    };
    setState(() {
      _classicSettings = mergedSettings;
      _savingOutline = true;
    });
    _editGeneration++;
    unawaited(_saveEpisodeDraftLocal(_panels));
    _outlineSaveDebounce?.cancel();
    _outlineSaveDebounce = Timer(const Duration(milliseconds: 600), () async {
      try {
        await ApiService.put(
          ApiEndpoints.authorEpisodeClassicSettings(widget.episodeId),
          body: {
            'classic_aspect_ratio': _aspectRatio,
            'classic_settings': _classicSettings,
          },
        );
      } catch (_) {
      } finally {
        if (mounted) setState(() => _savingOutline = false);
      }
    });
  }

  void _insertOutlineScriptSkeleton(String script) {
    final trimmed = script.trim();
    if (trimmed.isEmpty) return;
    final current = _quickScriptCtrl.text.trim();
    _quickScriptCtrl.text = current.isEmpty ? trimmed : '$current\n\n---\n\n$trimmed';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          context.strings.tr(
            'Scene outline inserted into Quick Write.',
            'Kerangka naskah dari Outline dimasukkan ke Tulis Cepat.',
          ),
        ),
      ),
    );
  }

  Future<void> _openUnifiedCastImportSheet() async {
    final s = context.strings;
    final result = await UnifiedCastImportSheet.show(
      context,
      seriesId: widget.seriesId,
      targetMode: 'classic',
      isObsidianDark: true,
      currentCastToSave: _cast.map((c) => c.toStorageJson()).toList(),
    );
    if (result == null || !mounted) return;
    final merged = <ClassicCastMember>[..._cast];
    final byKey = <String, int>{
      for (var i = 0; i < merged.length; i++) merged[i].charKey: i,
    };
    for (final raw in result.characters) {
      final member = ClassicCastMember.fromJson(raw);
      final existingIdx = byKey[member.charKey];
      if (existingIdx != null) {
        merged[existingIdx] = member;
      } else {
        byKey[member.charKey] = merged.length;
        merged.add(member);
      }
    }
    setState(() {
      _cast = merged;
      if (_activeSpeakerKey == 'me' && merged.isNotEmpty) {
        _activeSpeakerKey = merged.first.charKey;
      }
    });
    unawaited(_saveEpisodeDraftLocal(_panels));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          s.tr(
            '${result.importedCount} character(s) added, ${result.skippedCount} existing skipped.',
            '${result.importedCount} tokoh ditambahkan, ${result.skippedCount} sudah ada dilewati.',
          ),
        ),
        backgroundColor: const Color(0xFF10B981),
      ),
    );
  }

  Future<void> _openBackupRestoreSheet() async {
    final s = context.strings;
    final result = await ClassicBackupRestoreSheet.show(
      context,
      episodeId: widget.episodeId,
      episodeTitle: widget.episodeTitle,
    );
    if (result == null || !mounted) return;
    final parsedPanels = result.panels
        .map(
          (p) => ClassicStudioLogic.fromServerPanel(
            p,
            fallbackRatio: _aspectRatio,
          ),
        )
        .toList();
    final parsedChars = result.characters
        .map(ClassicCastMember.fromJson)
        .toList();

    // _commitPanels pushes the previous panels onto the Undo History stack first.
    _commitPanels(parsedPanels);
    setState(() {
      if (parsedChars.isNotEmpty) {
        _cast = parsedChars;
      }
      _knownServerUids = parsedPanels
          .map((p) => (p['panel_uid'] ?? '').toString())
          .where((id) => id.isNotEmpty)
          .toSet();
      _selectedIdx = parsedPanels.isEmpty
          ? 0
          : _selectedIdx.clamp(0, parsedPanels.length - 1);
    });
    unawaited(_saveEpisodeDraftLocal(parsedPanels));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          s.tr(
            'Restored ${result.restoredPanelsCount} slide(s) and ${result.restoredCharactersCount} character(s) (${result.mode}).',
            '${result.restoredPanelsCount} slide dan ${result.restoredCharactersCount} tokoh berhasil dipulihkan (${result.mode}).',
          ),
        ),
        backgroundColor: const Color(0xFF10B981),
        action: SnackBarAction(
          label: s.tr('Undo', 'Urungkan'),
          textColor: Colors.white,
          onPressed: _undo,
        ),
      ),
    );
  }

  void _setEpisodeEmojiStyle(String rawStyle) {
    final norm = normalizeClassicEmojiStyle(rawStyle);
    setState(() {
      _classicSettings = {..._classicSettings, 'emoji_style': norm};
    });
    _patchSelectedDoc({'emojiStyle': norm});
  }

  Future<void> _openComposerStoryReplySheet() async {
    var platform = (_composerStoryReply?['platform'] ?? 'ig_story').toString();
    if (platform != 'wa_status') platform = 'ig_story';
    final authorCtrl = TextEditingController(
      text: (_composerStoryReply?['authorName'] ??
              (_cast.isNotEmpty ? _cast.first.displayName : 'Sena'))
          .toString(),
    );
    final captionCtrl = TextEditingController(
      text: (_composerStoryReply?['caption'] ?? 'Hujan belum berhenti.')
          .toString(),
    );
    var bgPreset =
        resolveClassicStoryBgPreset(_composerStoryReply?['bgPreset']).id;
    var imageUrl = (_composerStoryReply?['imageUrl'] ?? '').toString();

    final saved = await showModalBottomSheet<Map<String, dynamic>?>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF141720),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              14,
              16,
              MediaQuery.viewInsetsOf(ctx).bottom + 16,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Balas Story / Status',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (_composerStoryReply != null)
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, <String, dynamic>{}),
                          child: const Text(
                            'Hapus',
                            style: TextStyle(color: Color(0xFFF87171)),
                          ),
                        ),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFD97706),
                        ),
                        onPressed: () => Navigator.pop(ctx, {
                          'platform': platform,
                          'authorName': authorCtrl.text.trim(),
                          'caption': captionCtrl.text.trim(),
                          if (imageUrl.isNotEmpty) 'imageUrl': imageUrl,
                          'bgPreset': bgPreset,
                        }),
                        child: const Text('Pakai'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 48,
                    child: SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'ig_story', label: Text('Story IG')),
                        ButtonSegment(
                          value: 'wa_status',
                          label: Text('Status WA'),
                        ),
                      ],
                      selected: {platform},
                      onSelectionChanged: (sel) {
                        if (sel.isNotEmpty) {
                          setModalState(() => platform = sel.first);
                        }
                      },
                    ),
                  ),
                  if (_cast.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final c in _cast)
                          ActionChip(
                            label: Text(c.displayName),
                            onPressed: () => setModalState(
                              () => authorCtrl.text = c.displayName,
                            ),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 10),
                  TextField(
                    controller: authorCtrl,
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                    decoration: const InputDecoration(
                      labelText: 'Nama pemilik Story / Status',
                      labelStyle: TextStyle(color: Colors.white70),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: captionCtrl,
                    maxLines: 2,
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                    decoration: const InputDecoration(
                      labelText: 'Caption Story / Status',
                      labelStyle: TextStyle(color: Colors.white70),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final p in classicStoryBgPresets)
                        ChoiceChip(
                          avatar: Container(
                            width: 14,
                            height: 14,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                colors: p.colors.map(Color.new).toList(),
                              ),
                            ),
                          ),
                          label: Text(p.labelId),
                          selected: bgPreset == p.id,
                          onSelected: (_) => setModalState(() => bgPreset = p.id),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                    ),
                    onPressed: () async {
                      final url = await ImageService.pickAndUploadToR2();
                      if (url != null && url.isNotEmpty) {
                        setModalState(
                          () => imageUrl = ClassicFase6Logic.sanitizeMediaUrl(url),
                        );
                      }
                    },
                    icon: const Icon(Icons.add_photo_alternate_outlined, size: 16),
                    label: Text(
                      imageUrl.isNotEmpty
                          ? 'Ganti Foto Story'
                          : 'Foto Story (Opsional)',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    authorCtrl.dispose();
    captionCtrl.dispose();
    if (!mounted || saved == null) return;
    setState(() {
      _composerStoryReply = saved.isEmpty
          ? null
          : ClassicStudioLogic.sanitizeStoryReply(saved);
    });
  }

  String get _resolvedSeriesTitle {
    final s = (widget.seriesTitle ?? '').trim();
    return s.isNotEmpty ? s : 'Altverse';
  }

  String get _resolvedShareUrl {
    final custom = (widget.shareUrl ?? '').trim();
    if (custom.isNotEmpty) return custom;
    return ApiConstants.episodeShareUrl(
      widget.seriesId,
      widget.episodeNumber ?? widget.episodeId,
      fallbackSeriesId: widget.seriesId,
      fallbackEpisodeId: widget.episodeId,
    );
  }

  void _goToSlide(int targetIndex) {
    if (_panels.isEmpty) return;
    final clamped = targetIndex.clamp(0, _panels.length - 1);
    if (clamped == _selectedIdx) return;
    setState(() => _selectedIdx = clamped);
    _syncInspectorControllersFromPanel(_panels[clamped]);
  }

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
    _outlineSaveDebounce?.cancel();
    _msgCtrl.dispose();
    _watermarkCtrl.dispose();
    _groupNameCtrl.dispose();
    _sbTimeCtrl.dispose();
    _sbCarrierCtrl.dispose();
    _sbBatteryCtrl.dispose();
    _quickScriptCtrl.dispose();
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
        'cast': _cast.map((c) => c.toStorageJson()).toList(),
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
        _isAuthorPro = data['is_author_pro'] == true;
        final rawTarget = settings['target_slides'];
        if (rawTarget is num) {
          _targetSlides = rawTarget.toInt().clamp(5, 100);
        }
        if (settings['auto_split_enabled'] is bool) {
          _autoSplitEnabled = settings['auto_split_enabled'] == true;
        }
        final rawCarry = settings['auto_split_carry_over']?.toString();
        if (rawCarry == 'repeat_last' ||
            rawCarry == 'divider' ||
            rawCarry == 'none') {
          _carryOverMode = rawCarry!;
        }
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
      if (_composerStoryReply != null)
        'storyReply': ClassicStudioLogic.cloneMap(_composerStoryReply!),
      'status': 'read',
    });

    final updatedDoc = ClassicStudioLogic.cloneMap(doc)
      ..addAll({
        if (!isMe && speaker != null) 'contactId': speaker.charKey,
        'messages': msgs,
      });
    if (_autoSplitEnabled && (cur['mode'] == null || cur['mode'] == 'chat')) {
      final candidate = {
        ...cur,
        'needs_rerender': true,
        'doc_json': updatedDoc,
      };
      final splitPanels = ClassicAutoSplit.autoSplitChatPanel(
        candidate,
        carryOverMode: _carryOverMode,
      );
      if (splitPanels.length > 1) {
        final next = _panels.map(ClassicStudioLogic.cloneMap).toList();
        next.replaceRange(_selectedIdx, _selectedIdx + 1, splitPanels);
        _commitPanels(next);
        setState(() => _selectedIdx = _selectedIdx + splitPanels.length - 1);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Chat melebihi 1 slide, otomatis dilanjutkan ke Slide #${_selectedIdx + 1}.',
            ),
          ),
        );
      } else {
        _patchSelectedDoc({
          if (!isMe && speaker != null) 'contactId': speaker.charKey,
          'messages': msgs,
        });
      }
    } else {
      _patchSelectedDoc({
        if (!isMe && speaker != null) 'contactId': speaker.charKey,
        'messages': msgs,
      });
    }
    _msgCtrl.clear();
    if (_composerPhotos.isNotEmpty || _composerStoryReply != null) {
      setState(() {
        _composerPhotos.clear();
        _composerStoryReply = null;
      });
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
      _lastSaveFailed = false;
      _panelErrors = {};
    });
    try {
      final mergedSettings = <String, dynamic>{
        ..._classicSettings,
        'watermark_text': ClassicPanelTokens.clampWatermarkText(
          _watermarkCtrl.text,
        ),
        'target_slides': _targetSlides,
        'auto_split_enabled': _autoSplitEnabled,
        'auto_split_carry_over': _carryOverMode,
        'panel_templates': _panelTemplates,
        'default_wa_wallpaper_url': _defaultWaWallpaperUrl,
        'emoji_style': _emojiStyle,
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
            defaultWaWallpaperUrl: _defaultWaWallpaperUrl,
            emojiStyle: _emojiStyle,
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
        setState(() => _lastSaveFailed = true);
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
          defaultWaWallpaperUrl: _defaultWaWallpaperUrl,
          emojiStyle: _emojiStyle,
          cast: _cast,
          docJson:
              (cur['doc_json'] as Map?)?.cast<String, dynamic>() ?? const {},
        ),
        context: context,
        aspectRatio: ratio,
      );
      final dir = await getTemporaryDirectory();
      final ext = captured.mimeType.contains('png') ? 'png' : 'jpg';
      final filename = buildClassicExportFilename(
        slideIndex: _selectedIdx + 1,
        episodeNumber: widget.episodeNumber,
        episodeTitle: widget.episodeTitle,
        seriesTitle: _resolvedSeriesTitle,
        ext: ext,
      );
      final file = File('${dir.path}/$filename');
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
    if (_saving) return;
    if (_panels.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppStrings.current.tr(
              'Add at least 1 slide before publishing.',
              'Tambahkan minimal 1 slide sebelum publish.',
            ),
          ),
        ),
      );
      return;
    }
    final ok = await _syncAndRenderDirty();
    if (!ok || !mounted) return;
    setState(() => _saving = true);
    try {
      final res = await ApiService.post(
        ApiEndpoints.authorEpisodePublish(widget.episodeId),
        body: {},
      );
      if (!mounted) return;
      if (res.success) {
        ApiService.invalidateCacheFor(
          ApiEndpoints.authorEpisodes(widget.seriesId),
        );
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppStrings.current.tr(
                'AU Classic episode published!',
                'Episode AU Classic berhasil dipublish!',
              ),
            ),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context, true);
      } else {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(userMessage(res))));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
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
            defaultWaWallpaperUrl: _defaultWaWallpaperUrl,
            emojiStyle: _emojiStyle,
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
        seriesTitle: _resolvedSeriesTitle,
        episodeTitle: widget.episodeTitle,
        episodeNumber: widget.episodeNumber,
        useCleanFilenames: true,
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

  void _insertPanelForModeSkin(
    String mode,
    String skin, {
    Map<String, dynamic>? extraDoc,
  }) {
    final pov = _cast.where((c) => c.isProtagonist).firstOrNull;
    final povTheme = pov?.defaultTheme == 'dark'
        ? 'dark'
        : pov?.defaultTheme == 'light'
        ? 'light'
        : ((_selectedPanel?['theme'] ?? 'light').toString() == 'dark'
              ? 'dark'
              : 'light');
    final aliases = pov != null
        ? ClassicAutoSplit.resolveContactAliasesForViewer(_cast, pov.charKey)
        : const <String, String>{};
    final hideWm =
        _isAuthorPro &&
        ((_selectedPanel?['doc_json'] as Map?)?['showWatermark'] == false);

    Map<String, dynamic> starter;
    if (const [
      'profile',
      'story',
      'story_notes',
      'live',
      'inbox',
      'corpo',
    ].contains(mode)) {
      starter = ClassicFase6Logic.createStarterPanel(
        mode: mode,
        skin: skin,
        cast: _cast,
        theme: povTheme,
        watermarkText: _watermarkCtrl.text,
        sortOrder: _panels.length + 1,
      );
    } else if (mode == 'dating') {
      starter = ClassicDatingLogic.createStarterPanel(
        skin: skin,
        cast: _cast,
        theme: povTheme,
        aspectRatio: _aspectRatio,
        watermarkText: _watermarkCtrl.text,
        sortOrder: _panels.length + 1,
      );
    } else if (mode == 'search') {
      starter = ClassicSearchLogic.createStarterPanel(
        theme: povTheme,
        aspectRatio: _aspectRatio,
        watermarkText: _watermarkCtrl.text,
        sortOrder: _panels.length + 1,
      );
    } else if (mode == 'post') {
      starter = ClassicStudioLogic.createStarterPostPanel(
        _cast,
        skin: skin,
        aspectRatio: _aspectRatio,
        watermarkText: _watermarkCtrl.text,
      );
    } else if (mode == 'narration') {
      starter = ClassicStudioLogic.createStarterNarrationPanel(
        skin: skin,
        aspectRatio: _aspectRatio,
        watermarkText: _watermarkCtrl.text,
      );
    } else if (mode == 'lockscreen') {
      starter = ClassicStudioLogic.createStarterLockscreenPanel(
        _cast,
        aspectRatio: _aspectRatio,
        watermarkText: _watermarkCtrl.text,
      );
    } else if (mode == 'call') {
      starter = ClassicStudioLogic.createStarterCallPanel(
        _cast,
        skin: skin,
        aspectRatio: _aspectRatio,
        watermarkText: _watermarkCtrl.text,
      );
    } else if (mode == 'image' || mode == 'cover') {
      starter = skin == 'cover_title'
          ? ClassicStudioLogic.createStarterCoverPanel(
              partLabel: 'PART 01',
              title: widget.episodeTitle,
              aspectRatio: _aspectRatio,
              watermarkText: _watermarkCtrl.text,
            )
          : ClassicStudioLogic.createStarterImagePanel(
              '',
              aspectRatio: _aspectRatio,
              watermarkText: _watermarkCtrl.text,
            );
    } else {
      starter = _makeStarterPanel();
    }

    final doc = ClassicStudioLogic.cloneMap(
      (starter['doc_json'] as Map?)?.cast<String, dynamic>() ?? {},
    );
    if (aliases.isNotEmpty) {
      doc['participantNameOverrides'] = Map<String, String>.from(aliases);
    }
    doc['showWatermark'] = !hideWm;
    if (extraDoc != null) doc.addAll(extraDoc);

    starter['mode'] = mode == 'cover' ? 'image' : mode;
    starter['skin'] = skin;
    starter['theme'] = povTheme;
    starter['aspect_ratio'] = _aspectRatio;
    starter['needs_rerender'] = true;
    starter['doc_json'] = doc;

    final next = _panels.map(ClassicStudioLogic.cloneMap).toList();
    final insertAt = next.isEmpty ? 0 : (_selectedIdx + 1).clamp(0, next.length);
    next.insert(insertAt, starter);
    _commitPanels(next);
    setState(() {
      _selectedIdx = insertAt;
      _activeStudioTab = 2;
    });
  }

  Future<void> _pickMultiImagesAsSlides() async {
    final picker = ImagePicker();
    final picked = await picker.pickMultiImage(imageQuality: 90);
    if (picked.isEmpty || !mounted) return;
    setState(() => _renderProgress = 'Mengunggah ${picked.length} foto...');
    final created = <Map<String, dynamic>>[];
    try {
      for (final xfile in picked) {
        final res = await ApiService.uploadMedia(File(xfile.path));
        if (!res.success) continue;
        final payload = (res.payload as Map?) ?? {};
        final url = (payload['path'] ?? payload['public_url'] ?? payload['url'] ?? '')
            .toString();
        if (url.isEmpty) continue;
        final slide = ClassicStudioLogic.createStarterImagePanel(
          url,
          aspectRatio: _aspectRatio,
          watermarkText: _watermarkCtrl.text,
        );
        if (_isAuthorPro &&
            ((_selectedPanel?['doc_json'] as Map?)?['showWatermark'] == false)) {
          (slide['doc_json'] as Map)['showWatermark'] = false;
        }
        created.add(slide);
      }
      if (!mounted) return;
      if (created.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gagal mengunggah foto slide.')),
        );
        return;
      }
      final next = _panels.map(ClassicStudioLogic.cloneMap).toList();
      final insertAt =
          next.isEmpty ? 0 : (_selectedIdx + 1).clamp(0, next.length);
      next.insertAll(insertAt, created);
      _commitPanels(next);
      setState(() {
        _selectedIdx = insertAt;
        _activeStudioTab = 3;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${created.length} slide gambar ditambahkan sesuai urutan pilih.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _renderProgress = null);
    }
  }

  void _openVisualSlidePicker() {
    showClassicSlidePickerSheet(
      context,
      onSelectCard: (card) => _insertPanelForModeSkin(
        card.mode,
        card.skin,
        extraDoc: {
          if (card.defaultHeaderStyle != null)
            'headerStyle': card.defaultHeaderStyle,
          if (card.defaultWallpaperPreset != null)
            'wallpaperPreset': card.defaultWallpaperPreset,
        },
      ),
      onSelectAnySkin: (mode, skin) => _insertPanelForModeSkin(mode, skin),
      onSelectItemWithDoc: (mode, skin, extraDoc) =>
          _insertPanelForModeSkin(mode, skin, extraDoc: extraDoc),
      onSelectMultiImages: () => unawaited(_pickMultiImagesAsSlides()),
      onOpenQuickScript: () => setState(() => _activeStudioTab = 1),
    );
  }

  void _handleAutoSplitNarration(
    List<String> pages,
    int cursorPageIdx,
    int cursorOffset,
  ) {
    final cur = _selectedPanel;
    if (cur == null || pages.length <= 1) return;
    final baseDoc =
        (cur['doc_json'] as Map?)?.cast<String, dynamic>() ?? const {};
    final basePage = int.tryParse((baseDoc['pageNumber'] ?? '1').toString()) ?? 1;
    final generated = <Map<String, dynamic>>[];
    for (var i = 0; i < pages.length; i++) {
      final doc = ClassicStudioLogic.cloneMap(baseDoc);
      doc['paragraphs'] = pages[i];
      doc['pageNumber'] = '${basePage + i}';
      if (i > 0 && (doc['sceneHeader'] ?? '').toString().isEmpty) {
        doc['sceneHeader'] = 'HALAMAN ${basePage + i}';
      }
      generated.add({
        if (i == 0) ...cur,
        if (i > 0) 'client_uid': ClassicStudioLogic.makeUid('nar_$i'),
        if (i > 0) 'panel_uid': null,
        'mode': 'narration',
        'skin': cur['skin'] ?? 'paper',
        'theme': cur['theme'] ?? 'light',
        'aspect_ratio': _aspectRatio,
        'needs_rerender': true,
        'doc_json': doc,
      });
    }
    final next = _panels.map(ClassicStudioLogic.cloneMap).toList();
    next.replaceRange(_selectedIdx, _selectedIdx + 1, generated);
    _commitPanels(next);
    setState(() {
      _selectedIdx = (_selectedIdx + cursorPageIdx).clamp(0, next.length - 1);
      _pendingNarrationCursor = cursorOffset;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Narasi melebihi 1 slide, otomatis dilanjutkan ke ${pages.length} slide.',
        ),
      ),
    );
  }

  Future<void> _saveProfilCharacter(ClassicCastMember member, bool isNew) async {
    final r2Key = _extractR2KeyFromUrl(member.avatarUrl);
    final payload = {
      'char_key': member.charKey,
      'display_name': member.displayName,
      'full_name': member.fullName,
      'handle': member.handle,
      'avatar_r2_key': ?r2Key,
      'avatar_color': member.avatarColor,
      'role_color': member.roleColor,
      'verified_tier': member.verifiedTier,
      'is_protagonist': member.isProtagonist,
      'gender': member.gender,
      'default_theme': member.defaultTheme,
      'contact_aliases': member.contactAliases,
      'sort_order': _cast.length,
    };
    final res = isNew
        ? await ApiService.post(
            ApiEndpoints.authorClassicCharacters(widget.seriesId),
            body: payload,
          )
        : await ApiService.put(
            ApiEndpoints.authorClassicCharacterUpdate(
              widget.seriesId,
              member.charKey,
            ),
            body: payload,
          );
    if (!mounted) return;
    if (!res.success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(userMessage(res))),
      );
      return;
    }
    var nextCast = isNew
        ? [..._cast, member]
        : _cast.map((c) => c.charKey == member.charKey ? member : c).toList();
    if (member.isProtagonist) {
      nextCast = nextCast
          .map((c) => c.copyWith(isProtagonist: c.charKey == member.charKey))
          .toList();
    }
    setState(() => _cast = nextCast);

    final activePov = nextCast.where((c) => c.isProtagonist).firstOrNull;
    if (activePov != null && _panels.isNotEmpty) {
      final aliases = ClassicAutoSplit.resolveContactAliasesForViewer(
        nextCast,
        activePov.charKey,
      );
      if (aliases.isNotEmpty) {
        final synced = _panels.map((p) {
          if ((p['mode'] ?? 'chat') != 'chat') return p;
          final cp = ClassicStudioLogic.cloneMap(p);
          final doc = (cp['doc_json'] as Map?)?.cast<String, dynamic>() ?? {};
          final existing =
              (doc['participantNameOverrides'] as Map?)?.cast<String, String>() ??
              {};
          doc['participantNameOverrides'] = {...existing, ...aliases};
          cp['doc_json'] = doc;
          cp['needs_rerender'] = true;
          return cp;
        }).toList();
        _commitPanels(synced);
      }
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Profil tokoh & POV tersimpan.')),
    );
  }

  Future<void> _deleteProfilCharacter(String charKey) async {
    final res = await ApiService.delete(
      ApiEndpoints.authorClassicCharacterUpdate(widget.seriesId, charKey),
    );
    if (!mounted) return;
    if (!res.success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(userMessage(res))),
      );
      return;
    }
    setState(() {
      _cast = _cast.where((c) => c.charKey != charKey).toList();
      if (_activeSpeakerKey == charKey) _activeSpeakerKey = 'me';
    });
  }

  Future<String?> _pickAvatarMedia() async {
    final file = await ImageService.pickForUpload();
    if (file == null) return null;
    final res = await ApiService.uploadMedia(file);
    if (!res.success) return null;
    final payload = (res.payload as Map?) ?? {};
    return (payload['path'] ?? payload['public_url'] ?? payload['url'])
        ?.toString();
  }

  Future<void> _pickWallpaperPhoto() async {
    final file = await ImageService.pickForUpload();
    if (file == null || !mounted) return;
    final res = await ApiService.uploadMedia(file);
    if (!mounted) return;
    if (!res.success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(userMessage(res))),
      );
      return;
    }
    final payload = (res.payload as Map?) ?? {};
    final url = (payload['path'] ?? payload['public_url'] ?? payload['url'] ?? '')
        .toString();
    if (url.isNotEmpty) {
      _patchSelectedDoc({'wallpaperPreset': 'custom', 'wallpaperUrl': url});
    }
  }

  Future<void> _pickDefaultWaWallpaper() async {
    final s = context.strings;
    final file = await ImageService.pickForUpload();
    if (file == null || !mounted) return;
    final res = await ApiService.uploadMedia(file);
    if (!mounted) return;
    if (!res.success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(userMessage(res))),
      );
      return;
    }
    final payload = (res.payload as Map?) ?? {};
    final rawUrl =
        (payload['path'] ?? payload['public_url'] ?? payload['url'] ?? '')
            .toString();
    final safeUrl = ClassicFase6Logic.sanitizeMediaUrl(rawUrl);
    if (safeUrl.isEmpty) return;
    final nextSettings = <String, dynamic>{
      ..._classicSettings,
      'default_wa_wallpaper_url': safeUrl,
    };
    setState(() => _classicSettings = nextSettings);
    // Mark WhatsApp panels using default wallpaper as needing rerender.
    final updated = _panels.map((p) {
      final mode = (p['mode'] ?? 'chat').toString();
      final skin = (p['skin'] ?? '').toString();
      final doc = (p['doc_json'] as Map?)?.cast<String, dynamic>() ?? const {};
      final preset = (doc['wallpaperPreset'] ?? 'default_wa').toString();
      final customUrl = (doc['wallpaperUrl'] ?? '').toString().trim();
      if (mode == 'chat' &&
          skin == 'whatsapp' &&
          preset == 'default_wa' &&
          customUrl.isEmpty) {
        return {...ClassicStudioLogic.cloneMap(p), 'needs_rerender': true};
      }
      return p;
    }).toList();
    _commitPanels(updated);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          s.tr(
            'Default WhatsApp wallpaper updated.',
            'Wallpaper bawaan WhatsApp diperbarui.',
          ),
        ),
        backgroundColor: const Color(0xFF10B981),
      ),
    );
  }

  Future<void> _clearDefaultWaWallpaper() async {
    final s = context.strings;
    final nextSettings = <String, dynamic>{
      ..._classicSettings,
      'default_wa_wallpaper_url': '',
    };
    setState(() => _classicSettings = nextSettings);
    _editGeneration++;
    await _saveEpisodeDraftLocal(_panels);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          s.tr(
            'Default WhatsApp wallpaper cleared.',
            'Wallpaper bawaan WhatsApp dihapus.',
          ),
        ),
      ),
    );
  }

  Future<void> _syncAllChatsToPov(
    String povCharKey,
    String? primaryPartnerKey,
  ) async {
    final s = context.strings;
    final prevPovKey = _cast
        .where((c) => c.isProtagonist)
        .firstOrNull
        ?.charKey;
    final result = ClassicStudioLogic.syncAllChatPanelsToPov(
      panels: _panels,
      cast: _cast,
      povCharKey: povCharKey,
      primaryPartnerKey: primaryPartnerKey,
      previousPovCharKey: prevPovKey,
    );
    final nextCast = _cast
        .map((c) => c.copyWith(isProtagonist: c.charKey == povCharKey))
        .toList();
    setState(() => _cast = nextCast);
    if (result.changedCount > 0) {
      // _commitPanels pushes previous state to Undo History first so 1-tap Undo works.
      _commitPanels(result.panels);
    }
    final povChar = nextCast.where((c) => c.charKey == povCharKey).firstOrNull;
    if (povChar != null && prevPovKey != povCharKey) {
      unawaited(
        ApiService.put(
          ApiEndpoints.authorClassicCharacterUpdate(
            widget.seriesId,
            povChar.charKey,
          ),
          body: {
            'char_key': povChar.charKey,
            'display_name': povChar.displayName,
            'full_name': povChar.fullName,
            'handle': povChar.handle,
            'avatar_color': povChar.avatarColor,
            'role_color': povChar.roleColor,
            'verified_tier': povChar.verifiedTier,
            'is_protagonist': true,
            'gender': povChar.gender,
            'default_theme': povChar.defaultTheme,
            'contact_aliases': povChar.contactAliases,
          },
        ),
      );
    }
    if (!mounted) return;
    final povName = povChar?.displayName ?? povCharKey;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.changedCount > 0
              ? s.tr(
                  '${result.changedCount} chat slide(s) synced to $povName POV.',
                  '${result.changedCount} slide chat disesuaikan ke POV $povName.',
                )
              : s.tr(
                  'All chat slides already match $povName POV.',
                  'Semua slide chat sudah sesuai dengan POV $povName.',
                ),
        ),
        action: result.changedCount > 0
            ? SnackBarAction(
                label: s.tr('Undo', 'Urungkan'),
                onPressed: _undo,
              )
            : null,
      ),
    );
  }

  Future<void> _quickCreateContactDialog() async {
    final s = context.strings;
    final result = await showDialog<({String name, String color})>(
      context: context,
      builder: (_) => _QuickContactDialog(
        defaultColor:
            const [
              '#EA580C',
              '#E11D48',
              '#2563EB',
              '#059669',
              '#7C3AED',
              '#0891B2',
              '#CA8A04',
            ][_cast.length % 7],
      ),
    );
    if (result == null || result.name.trim().isEmpty || !mounted) return;
    final name = result.name.trim();
    final charKey = ClassicStudioLogic.makeUid('c');
    final handle = name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9_]+'), '_');
    final member = ClassicCastMember(
      charKey: charKey,
      displayName: name,
      handle: handle.isEmpty ? charKey : handle,
      avatarColor: result.color,
      roleColor: result.color,
    );
    final response = await ApiService.post(
      ApiEndpoints.authorClassicCharacters(widget.seriesId),
      body: {
        'char_key': member.charKey,
        'display_name': member.displayName,
        'handle': member.handle,
        'avatar_color': member.avatarColor,
        'role_color': member.roleColor,
        'verified_tier': 'none',
        'sort_order': _cast.length,
      },
    );
    if (!mounted) return;
    if (!response.success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(userMessage(response))),
      );
      return;
    }
    setState(() {
      _cast = [..._cast, member];
      _activeSpeakerKey = member.charKey;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          s.tr(
            'Contact "$name" created and selected.',
            'Kontak "$name" dibuat dan langsung dipilih.',
          ),
        ),
        backgroundColor: const Color(0xFF10B981),
      ),
    );
  }

  Future<void> _quickCreateGroupDialog() async {
    final cur = _selectedPanel;
    if (cur == null) return;
    final s = context.strings;
    final doc = (cur['doc_json'] as Map?)?.cast<String, dynamic>() ?? const {};
    final initialName = (doc['groupName'] ?? '').toString().trim();
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _QuickGroupDialog(initialName: initialName),
    );
    if (name == null || name.trim().isEmpty || !mounted) return;
    final cleanName = name.trim();
    _groupNameCtrl.text = cleanName;
    _patchSelectedDoc({
      'isGroup': true,
      'groupName': cleanName,
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          s.tr(
            'Group chat "$cleanName" enabled on this slide.',
            'Mode grup "$cleanName" diaktifkan pada slide ini.',
          ),
        ),
        backgroundColor: const Color(0xFF10B981),
      ),
    );
  }

  void _updateSelectedFontScale(double nextScale) {
    final clamped = clampClassicFontScale(nextScale);
    _patchSelectedDoc({'fontScale': clamped});
  }

  void _cancelExport() {
    if (!_exportingZip) return;
    setState(() {
      _exportCancelled = true;
      _renderProgress = 'Membatalkan ekspor...';
    });
  }

  Future<void> _moveOverflowPanels() async {
    if (_isMovingOverflow || _panels.length <= _targetSlides) return;
    setState(() => _isMovingOverflow = true);
    try {
      final hasUnsaved = _panels.any(
        (p) => (p['panel_uid'] ?? '').toString().isEmpty,
      );
      if (hasUnsaved) {
        final ok = await _syncAndRenderDirty(render: false);
        if (!ok || !mounted) return;
      }
      final res = await ApiService.post(
        ApiEndpoints.authorEpisodeClassicMoveOverflow(widget.episodeId),
        body: {'from_position': _targetSlides + 1},
      );
      if (!mounted) return;
      if (!res.success || res.payload is! Map) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(userMessage(res))),
        );
        return;
      }
      final payload = (res.payload as Map).cast<String, dynamic>();
      final movedUids = ((payload['moved_panel_uids'] as List?) ?? const [])
          .map((e) => e.toString())
          .toSet();
      final kept = _panels
          .where((p) => !movedUids.contains((p['panel_uid'] ?? '').toString()))
          .toList();
      _knownServerUids.removeAll(movedUids);
      _commitPanels(kept);
      setState(() {
        _selectedIdx = kept.isEmpty ? 0 : _selectedIdx.clamp(0, kept.length - 1);
      });
      final targetTitle =
          (payload['target_episode_title'] ?? 'episode berikutnya').toString();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${payload['moved_count'] ?? movedUids.length} slide dipindahkan ke "$targetTitle".',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _isMovingOverflow = false);
    }
  }

  Future<void> _exportSelectedFormat(
    List<int> indices,
    String format, {
    String? presetId,
  }) async {
    if (_exportingZip || indices.isEmpty) return;
    final preset = presetId != null ? classicExportPresetById(presetId) : null;
    setState(() {
      _exportingZip = true;
      _exportCancelled = false;
      _exportCurrent = 0;
      _exportTotal = indices.length;
    });
    try {
      final slides = <ClassicPromoSlideBytes>[];
      final jpegPages = <PdfJpegPage>[];
      for (var i = 0; i < indices.length; i++) {
        if (!mounted || _exportCancelled) return;
        final slideIdx = indices[i];
        if (slideIdx < 0 || slideIdx >= _panels.length) continue;
        final panel = _panels[slideIdx];
        setState(() {
          _exportCurrent = i + 1;
          _renderProgress =
              'Membuat gambar ${i + 1} / ${indices.length}...';
        });
        final ratio = preset != null
            ? preset.aspectRatio
            : (panel['aspect_ratio'] ?? _aspectRatio).toString();
        final captured = await _captureEngine.captureOffscreenWidget(
          ClassicSlideCanvas(
            mode: (panel['mode'] ?? 'chat').toString(),
            skin: (panel['skin'] ?? 'whatsapp').toString(),
            theme: (panel['theme'] ?? 'light').toString(),
            aspectRatio: ratio,
            slideNumber: slideIdx + 1,
            watermarkText: _watermarkCtrl.text,
            defaultWaWallpaperUrl: _defaultWaWallpaperUrl,
            emojiStyle: _emojiStyle,
            cast: _cast,
            docJson:
                (panel['doc_json'] as Map?)?.cast<String, dynamic>() ?? const {},
          ),
          context: context,
          aspectRatio: ratio,
        );
        if (!mounted || _exportCancelled) return;
        final rawBytes = Uint8List.fromList(captured.bytes);
        slides.add(
          ClassicPromoSlideBytes(
            index: slideIdx + 1,
            mimeType: captured.mimeType,
            bytes: rawBytes,
          ),
        );
        if (format == 'pdf') {
          final decoded = img.decodeImage(rawBytes);
          if (decoded != null) {
            final jpg = Uint8List.fromList(img.encodeJpg(decoded, quality: 90));
            jpegPages.add(
              PdfJpegPage(
                bytes: jpg,
                width: decoded.width,
                height: decoded.height,
              ),
            );
          }
        }
      }
      if (slides.isEmpty || !mounted || _exportCancelled) return;
      final dir = await getTemporaryDirectory();
      final ts = DateTime.now().millisecondsSinceEpoch;
      if (format == 'png' && slides.length == 1) {
        final ext = slides.first.mimeType.contains('png') ? 'png' : 'jpg';
        final name = buildClassicExportFilename(
          slideIndex: slides.first.index,
          episodeNumber: widget.episodeNumber,
          episodeTitle: widget.episodeTitle,
          seriesTitle: _resolvedSeriesTitle,
          ext: ext,
        );
        final f = File('${dir.path}/$name');
        await f.writeAsBytes(slides.first.bytes, flush: true);
        await SharePlus.instance.share(ShareParams(files: [XFile(f.path)]));
      } else if (format == 'pdf' && jpegPages.isNotEmpty) {
        final pdfBytes = ClassicAutoSplit.buildPdfBytesFromJpegs(jpegPages);
        final safeBase = sanitizeClassicFilenameSegment(
          widget.episodeTitle,
          fallback: 'episode-${widget.episodeId}',
        );
        final f = File('${dir.path}/$safeBase-$ts.pdf');
        await f.writeAsBytes(pdfBytes, flush: true);
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile(f.path)],
            text: '${widget.episodeTitle} (${slides.length} slide)',
          ),
        );
      } else {
        final zipBytes = ClassicFase6Logic.buildPromoPackZipBytes(
          seriesTitle: _resolvedSeriesTitle,
          episodeTitle: widget.episodeTitle,
          episodeNumber: widget.episodeNumber,
          useCleanFilenames: true,
          slides: slides,
          watermarkText: _watermarkCtrl.text,
        );
        final presetTag = preset != null ? '-${preset.id}' : '';
        final f = File(
          '${dir.path}/altverse-slides-ep${widget.episodeId}$presetTag-$ts.zip',
        );
        await f.writeAsBytes(zipBytes, flush: true);
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile(f.path)],
            text: ClassicFase6Logic.buildPromoCaption(
              seriesTitle: _resolvedSeriesTitle,
              episodeTitle: widget.episodeTitle,
              panelCount: slides.length,
              watermarkText: _watermarkCtrl.text,
            ),
          ),
        );
      }
    } finally {
      final wasCancelled = _exportCancelled;
      if (mounted) {
        setState(() {
          _exportingZip = false;
          _exportCancelled = false;
          _exportCurrent = 0;
          _exportTotal = 0;
          _renderProgress = null;
        });
        if (wasCancelled) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                context.strings.tr('Export cancelled.', 'Ekspor dibatalkan.'),
              ),
            ),
          );
        }
      }
    }
  }

  Future<void> _shareToXGroup(
    List<int> groupIndices,
    int postNum,
    int totalPosts,
  ) async {
    if (_exportingZip || groupIndices.isEmpty) return;
    setState(() {
      _exportingZip = true;
      _exportCancelled = false;
      _exportCurrent = 0;
      _exportTotal = groupIndices.length;
    });
    try {
      final dir = await getTemporaryDirectory();
      final files = <XFile>[];
      for (var i = 0; i < groupIndices.length; i++) {
        if (!mounted || _exportCancelled) return;
        final slideIdx = groupIndices[i];
        if (slideIdx < 0 || slideIdx >= _panels.length) continue;
        final panel = _panels[slideIdx];
        setState(() {
          _exportCurrent = i + 1;
          _renderProgress =
              'Post X $postNum/$totalPosts (${i + 1}/${groupIndices.length})...';
        });
        final ratio = (panel['aspect_ratio'] ?? _aspectRatio).toString();
        final captured = await _captureEngine.captureOffscreenWidget(
          ClassicSlideCanvas(
            mode: (panel['mode'] ?? 'chat').toString(),
            skin: (panel['skin'] ?? 'whatsapp').toString(),
            theme: (panel['theme'] ?? 'light').toString(),
            aspectRatio: ratio,
            slideNumber: slideIdx + 1,
            watermarkText: _watermarkCtrl.text,
            defaultWaWallpaperUrl: _defaultWaWallpaperUrl,
            emojiStyle: _emojiStyle,
            cast: _cast,
            docJson:
                (panel['doc_json'] as Map?)?.cast<String, dynamic>() ?? const {},
          ),
          context: context,
          aspectRatio: ratio,
        );
        final ext = captured.mimeType.contains('png') ? 'png' : 'jpg';
        final filename = buildClassicExportFilename(
          slideIndex: slideIdx + 1,
          episodeNumber: widget.episodeNumber,
          episodeTitle: widget.episodeTitle,
          seriesTitle: _resolvedSeriesTitle,
          ext: ext,
        );
        final f = File('${dir.path}/$filename');
        await f.writeAsBytes(captured.bytes, flush: true);
        files.add(XFile(f.path));
      }
      if (files.isNotEmpty) {
        await SharePlus.instance.share(
          ShareParams(
            files: files,
            text: '${widget.episodeTitle} ($postNum/$totalPosts) #AUAltVerse',
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _exportingZip = false;
          _renderProgress = null;
        });
      }
    }
  }

  void _openAppearanceSheet() {
    final cur = _selectedPanel;
    if (cur == null) return;
    showClassicChatAppearanceSheet(
      context,
      panel: cur,
      aspectRatio: _aspectRatio,
      isAuthorPro: _isAuthorPro,
      watermarkText: _watermarkCtrl.text,
      autoSplitEnabled: _autoSplitEnabled,
      carryOverMode: _carryOverMode,
      defaultWaWallpaperUrl: _defaultWaWallpaperUrl,
      emojiStyle: _emojiStyle,
      onChangeSkin: (skin) => _patchSelected({'skin': skin}),
      onChangeTheme: (theme) => _patchSelected({'theme': theme}),
      onChangeAspectRatio: (r) {
        setState(() => _aspectRatio = r);
        _commitPanels(_panels);
      },
      onPatchDoc: _patchSelectedDoc,
      onChangeWatermarkText: (val) {
        _watermarkCtrl.text = val;
        _patchSelectedDoc({'watermarkText': val});
      },
      onToggleAutoSplit: (v) => setState(() => _autoSplitEnabled = v),
      onChangeCarryOver: (v) => setState(() => _carryOverMode = v),
      onChangeEmojiStyle: _setEpisodeEmojiStyle,
      onPickWallpaperPhoto: () => unawaited(_pickWallpaperPhoto()),
      onPickDefaultWaWallpaper: () => unawaited(_pickDefaultWaWallpaper()),
      onClearDefaultWaWallpaper: () => unawaited(_clearDefaultWaWallpaper()),
    );
  }

  void _generateQuickScript() {
    final generated = ClassicAutoSplit.parseQuickScriptToPanels(
      _quickScriptCtrl.text,
      cast: _cast,
      aspectRatio: _aspectRatio,
      chatSkin: _quickScriptSkin,
      carryOverMode: _carryOverMode,
      watermarkText: _watermarkCtrl.text,
      showWatermark: _isAuthorPro
          ? ((_selectedPanel?['doc_json'] as Map?)?['showWatermark'] != false)
          : true,
      defaultTheme: (_selectedPanel?['theme'] ?? 'light').toString(),
    );
    if (generated.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Tulis naskah dulu (contoh: Aru: kamu masih di kampus?).'),
        ),
      );
      return;
    }
    final next = [..._panels, ...generated];
    _commitPanels(next);
    _quickScriptCtrl.clear();
    setState(() {
      _selectedIdx = _panels.length - generated.length;
      _activeStudioTab = 3;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${generated.length} slide berhasil dibuat dari Tulis Cepat!'),
      ),
    );
  }

  Widget _buildQuickScriptTab() => ListView(
    padding: const EdgeInsets.fromLTRB(14, 14, 14, 96),
    children: [
      ClassicSceneOutlinePanel(
        items: _outlineItems,
        cast: _cast,
        isSaving: _savingOutline,
        onChanged: _onOutlineItemsChanged,
        onInsertScriptSkeleton: _insertOutlineScriptSkeleton,
        onDiscussWithAi: () => unawaited(_openAi()),
      ),
      const SizedBox(height: 14),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.03),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Tulis Cepat',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Campur narasi novel dan dialog "Nama: pesan". Otomatis memakai POV tokoh utama, alias kontak, dan Auto-Split.',
              style: TextStyle(color: Colors.white60, fontSize: 12, height: 1.4),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final app in const [
                  ('whatsapp', 'WhatsApp'),
                  ('imessage_glass', 'iMessage'),
                  ('ig_dm', 'DM IG'),
                  ('line', 'LINE'),
                ])
                  ChoiceChip(
                    label: Text(app.$2),
                    selected: _quickScriptSkin == app.$1,
                    onSelected: (_) => setState(() => _quickScriptSkin = app.$1),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _quickScriptCtrl,
              maxLines: 10,
              style: const TextStyle(color: Colors.white, fontSize: 13),
              decoration: InputDecoration(
                hintText:
                    '[narasi]\nMalam itu hujan turun sejak sore...\n\n[chat]\nAru: kamu masih di kampus?\nKalu: masih, lagi ngoreksi UTS',
                hintStyle: const TextStyle(color: Colors.white38, fontSize: 12),
                filled: true,
                fillColor: Colors.black26,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Tip: tulis --- untuk memaksa pindah slide.',
                    style: TextStyle(color: Colors.white54, fontSize: 11.5),
                  ),
                ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFD97706),
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 48),
                  ),
                  onPressed: _generateQuickScript,
                  icon: const Icon(Icons.description_rounded, size: 16),
                  label: const Text('Jadikan Slide'),
                ),
              ],
            ),
          ],
        ),
      ),
    ],
  );

  Widget _bottomStudioNav() => NavigationBar(
    height: 62,
    backgroundColor: const Color(0xFF12151E),
    indicatorColor: const Color(0x33F59E0B),
    selectedIndex: _activeStudioTab,
    onDestinationSelected: (idx) => setState(() => _activeStudioTab = idx),
    destinations: [
      const NavigationDestination(
        icon: Icon(Icons.people_outline_rounded),
        label: '1. Profil & POV',
      ),
      const NavigationDestination(
        icon: Icon(Icons.edit_note_rounded),
        label: '2. Tulis Cepat',
      ),
      const NavigationDestination(
        icon: Icon(Icons.tune_rounded),
        label: '3. Editor',
      ),
      NavigationDestination(
        icon: const Icon(Icons.grid_view_rounded),
        label: '4. Deretan (${_panels.length})',
      ),
    ],
  );

  void _moveSlide(int delta) {
    final target = _selectedIdx + delta;
    if (target < 0 || target >= _panels.length) return;
    final next = _panels.map(ClassicStudioLogic.cloneMap).toList();
    final moved = next.removeAt(_selectedIdx);
    next.insert(target, moved);
    _commitPanels(next);
    setState(() => _selectedIdx = target);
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
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Center(
                    child: ChoiceChip(
                      label: const Text('Kamu'),
                      selected: _activeSpeakerKey == 'me',
                      onSelected: (_) =>
                          setState(() => _activeSpeakerKey = 'me'),
                    ),
                  ),
                ),
                for (final cast in _cast)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Center(
                      child: ChoiceChip(
                        label: Text(cast.displayName),
                        selected: _activeSpeakerKey == cast.charKey,
                        onSelected: (_) =>
                            setState(() => _activeSpeakerKey = cast.charKey),
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: TextButton.icon(
                    key: const Key('classic_inline_new_contact_compact'),
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFFFCD34D),
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: _quickCreateContactDialog,
                    icon: const Icon(Icons.person_add_rounded, size: 17),
                    label: Text(
                      context.strings.tr('+ New Contact', '+ Kontak baru'),
                    ),
                  ),
                ),
                TextButton.icon(
                  key: const Key('classic_inline_new_group_compact'),
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.white70,
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: _quickCreateGroupDialog,
                  icon: const Icon(Icons.group_add_rounded, size: 17),
                  label: Text(
                    context.strings.tr('+ New Group', '+ Grup baru'),
                  ),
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
                style: IconButton.styleFrom(
                  backgroundColor: const Color(0xFFD97706),
                  foregroundColor: Colors.white,
                  minimumSize: const Size(48, 48),
                ),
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
            title: widget.episodeTitle,
            aspectRatio: _aspectRatio,
            watermarkText: _watermarkCtrl.text,
            defaultWaWallpaperUrl: _defaultWaWallpaperUrl,
            emojiStyle: _emojiStyle,
            panels: _panels,
            cast: _cast,
            onEditSlide: (idx) => setState(() {
              _selectedIdx = idx.clamp(0, _panels.isEmpty ? 0 : _panels.length - 1);
              _activeStudioTab = 2;
              _isPreviewMode = false;
            }),
            onInsertAfter: (idx) {
              setState(() {
                _selectedIdx = idx.clamp(0, _panels.isEmpty ? 0 : _panels.length - 1);
              });
              _openVisualSlidePicker();
            },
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
    final s = context.strings;
    final cur = _selectedPanel;
    final dirtyCount = ClassicStudioLogic.findDirtyPanels(_panels).length;
    final hasUnsaved =
        dirtyCount > 0 ||
        (_aiSyncedSignature != null && _aiSyncedSignature != _aiSignature());
    final hasSaveError = _panelErrors.isNotEmpty || _lastSaveFailed;
    final isBusy = _saving || _renderProgress != null;
    final Color statusColor = hasSaveError
        ? const Color(0xFFE11D48)
        : isBusy || hasUnsaved
        ? const Color(0xFFF59E0B)
        : const Color(0xFF10B981);
    final String statusLabel = _renderProgress != null
        ? _renderProgress!
        : _saving
        ? s.tr('Saving...', 'Menyimpan...')
        : hasSaveError
        ? s.tr('Save failed', 'Gagal simpan')
        : hasUnsaved
        ? s.tr('Unsaved', 'Belum disimpan')
        : s.tr('Saved', 'Tersimpan');
    final chatSlideCount = _panels
        .where((p) => (p['mode'] ?? 'chat').toString() == 'chat')
        .length;
    final curKey = cur == null
        ? ''
        : (cur['panel_uid'] ?? cur['client_uid'] ?? '$_selectedIdx').toString();
    final curErr = curKey.isNotEmpty ? _panelErrors[curKey] : null;
    final compact = MediaQuery.sizeOf(context).width < 760;
    final toolbarButtonStyle = TextButton.styleFrom(
      minimumSize: const Size(48, 48),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      foregroundColor: const Color(0xFFF59E0B),
      textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
    );
    final testReadAction = TextButton(
      style: toolbarButtonStyle.copyWith(
        foregroundColor: const WidgetStatePropertyAll(Colors.white),
      ),
      onPressed: _panels.isEmpty ? null : _openCarouselPreview,
      child: const Text('Coba Baca'),
    );
    final saveAction = TextButton(
      style: toolbarButtonStyle,
      onPressed: _loading || _saving ? null : _syncAndRenderDirty,
      child: Text(_saving ? 'Menyimpan...' : 'Simpan'),
    );
    final publishAction = TextButton(
      style: toolbarButtonStyle.copyWith(
        foregroundColor: const WidgetStatePropertyAll(Color(0xFF10B981)),
      ),
      onPressed: _loading || _saving ? null : _publishEpisode,
      child: const Text('Terbitkan'),
    );
    return Scaffold(
      backgroundColor: const Color(0xFF0D0F14),
      appBar: AppBar(
        backgroundColor: const Color(0xFF12151E),
        foregroundColor: Colors.white,
        centerTitle: false,
        titleSpacing: compact ? 8 : null,
        title: Row(
          children: [
            if (!compact) ...[
              const IosRealAppIcon(appKey: 'whatsapp', size: 24),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.episodeTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15, color: Colors.white),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: statusColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          statusLabel,
                          key: const Key('classic_save_status_label'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: statusColor,
                          ),
                        ),
                      ),
                      if (hasSaveError && !_saving) ...[
                        const SizedBox(width: 6),
                        InkWell(
                          key: const Key('classic_save_retry_pill'),
                          onTap: _syncAndRenderDirty,
                          borderRadius: BorderRadius.circular(6),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 1,
                            ),
                            child: Text(
                              s.tr('Retry', 'Coba lagi'),
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFFFCD34D),
                                decoration: TextDecoration.underline,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        bottom: compact
            ? PreferredSize(
                preferredSize: const Size.fromHeight(48),
                child: Row(
                  children: [
                    Expanded(child: testReadAction),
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
              icon: const Icon(Icons.play_circle_outline_rounded),
              tooltip: 'Pratinjau Pembaca (Coba Baca)',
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
              } else if (val == 'backup_restore') {
                unawaited(_openBackupRestoreSheet());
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
                  child: const Text('Pratinjau Pembaca (Coba Baca)'),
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
              const PopupMenuItem(
                value: 'backup_restore',
                child: Text('Cadangkan / Pulihkan JSON'),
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
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_activeStudioTab == 2 &&
              compact &&
              !_isPreviewMode &&
              cur != null &&
              (cur['mode'] == null || cur['mode'] == 'chat'))
            _anchoredComposer(),
          _bottomStudioNav(),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _activeStudioTab == 0
          ? ClassicProfilPovView(
              characters: _cast,
              onSaveCharacter: _saveProfilCharacter,
              onDeleteCharacter: _deleteProfilCharacter,
              onPickAvatar: _pickAvatarMedia,
              chatSlideCount: chatSlideCount,
              onSyncAllChatsToPov: _syncAllChatsToPov,
              defaultWaWallpaperUrl: _defaultWaWallpaperUrl,
              onPickDefaultWaWallpaper: _pickDefaultWaWallpaper,
              onClearDefaultWaWallpaper: _clearDefaultWaWallpaper,
              onOpenUnifiedCastImport: _openUnifiedCastImportSheet,
            )
          : _activeStudioTab == 1
          ? _buildQuickScriptTab()
          : _activeStudioTab == 3
          ? ClassicDeretanSlideView(
              panels: _panels,
              selectedIdx: _selectedIdx,
              cast: _cast,
              aspectRatio: _aspectRatio,
              watermarkText: _watermarkCtrl.text,
              targetSlides: _targetSlides,
              seriesTitle: _resolvedSeriesTitle,
              episodeTitle: widget.episodeTitle,
              episodeNumber: widget.episodeNumber,
              seriesSynopsis: widget.seriesSynopsis ?? '',
              shareUrl: _resolvedShareUrl,
              defaultWaWallpaperUrl: _defaultWaWallpaperUrl,
              emojiStyle: _emojiStyle,
              exportCurrent: _exportCurrent,
              exportTotal: _exportTotal,
              onCancelExport: _cancelExport,
              onExportWithPreset: (indices, fmt, presetId) => unawaited(
                _exportSelectedFormat(indices, fmt, presetId: presetId),
              ),
              onChangeTargetSlides: (t) => setState(() => _targetSlides = t),
              onSelectSlide: (idx) => setState(() {
                _selectedIdx = idx;
                _activeStudioTab = 2;
              }),
              onOpenAddPicker: _openVisualSlidePicker,
              onDeleteSlide: (idx) {
                setState(() => _selectedIdx = idx);
                unawaited(_confirmAndDeleteCurrentSlide());
              },
              onDeleteMultipleSlides: (indices) {
                final idxSet = indices.toSet();
                final kept = [
                  for (var i = 0; i < _panels.length; i++)
                    if (!idxSet.contains(i)) _panels[i],
                ];
                if (kept.isEmpty) return;
                _commitPanels(kept);
                setState(
                  () => _selectedIdx = _selectedIdx.clamp(0, kept.length - 1),
                );
              },
              onMoveOverflow: () => unawaited(_moveOverflowPanels()),
              isMovingOverflow: _isMovingOverflow,
              onExportSelected: (indices, fmt) =>
                  unawaited(_exportSelectedFormat(indices, fmt)),
              onShareToXGroup: (grp, pNum, total) =>
                  unawaited(_shareToXGroup(grp, pNum, total)),
              isExporting: _exportingZip,
            )
          : ListView(
              padding: const EdgeInsets.all(14),
              children: [
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.04),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: const Text(
                    'Alur cepat: 1. Atur Profil & POV -> 2. Tulis Cepat / 3. Editor -> 4. Cek Deretan & Coba Baca -> Simpan & Terbitkan.',
                    style: TextStyle(color: Colors.white70, fontSize: 11.5),
                  ),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _saving || _recoveryPending ? null : _openAi,
                      icon: const Icon(Icons.psychology_outlined),
                      label: const Text('Teman AI'),
                    ),
                    TextButton(
                      onPressed: _saving || cur == null || _recoveryPending
                          ? null
                          : () => _openAi(inline: true),
                      child: const Text('Poles slide ini dengan AI'),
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
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    IconButton(
                      key: const Key('classic_prev_slide_btn'),
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      tooltip: s.tr('Previous slide', 'Slide sebelumnya'),
                      onPressed: _selectedIdx > 0
                          ? () => _goToSlide(_selectedIdx - 1)
                          : null,
                      icon: const Icon(
                        Icons.chevron_left_rounded,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      'Slide ${_panels.isEmpty ? 0 : _selectedIdx + 1} / ${_panels.length}',
                      key: const Key('classic_slide_counter'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    IconButton(
                      key: const Key('classic_next_slide_btn'),
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      tooltip: s.tr('Next slide', 'Slide berikutnya'),
                      onPressed: _selectedIdx < _panels.length - 1
                          ? () => _goToSlide(_selectedIdx + 1)
                          : null,
                      icon: const Icon(
                        Icons.chevron_right_rounded,
                        color: Colors.white,
                      ),
                    ),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        foregroundColor: const Color(0xFFF59E0B),
                      ),
                      onPressed: _openVisualSlidePicker,
                      icon: const Icon(Icons.add),
                      label: const Text('Tambah slide'),
                    ),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        foregroundColor: Colors.white,
                      ),
                      onPressed: cur == null ? null : _openAppearanceSheet,
                      icon: const Icon(Icons.tune_rounded, size: 17),
                      label: const Text('Tampilan'),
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
                            defaultWaWallpaperUrl: _defaultWaWallpaperUrl,
                            emojiStyle: _emojiStyle,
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
                if (cur != null && !_isPreviewMode) ...[
                  const SizedBox(height: 10),
                  Builder(
                    builder: (_) {
                      final doc =
                          (cur['doc_json'] as Map?)?.cast<String, dynamic>() ??
                          const {};
                      final fontScale = clampClassicFontScale(
                        doc['fontScale'] as num?,
                      );
                      final pct = (fontScale * 100).round();
                      return Container(
                        key: const Key('classic_font_scale_bar'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF141720),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.1),
                          ),
                        ),
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            Text(
                              s.tr('Text size:', 'Ukuran teks:'),
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  key: const Key('classic_font_scale_dec'),
                                  constraints: const BoxConstraints(
                                    minWidth: 48,
                                    minHeight: 48,
                                  ),
                                  tooltip: s.tr(
                                    'Decrease text size',
                                    'Perkecil teks',
                                  ),
                                  onPressed: fontScale <= classicFontScaleMin
                                      ? null
                                      : () => _updateSelectedFontScale(
                                          stepClassicFontScale(fontScale, -1),
                                        ),
                                  icon: const Text(
                                    'A-',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                TextButton(
                                  key: const Key('classic_font_scale_reset'),
                                  style: TextButton.styleFrom(
                                    minimumSize: const Size(56, 48),
                                    foregroundColor: fontScale == 1.0
                                        ? Colors.white
                                        : const Color(0xFFF59E0B),
                                  ),
                                  onPressed: fontScale == 1.0
                                      ? null
                                      : () => _updateSelectedFontScale(1.0),
                                  child: Text(
                                    '$pct%',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  key: const Key('classic_font_scale_inc'),
                                  constraints: const BoxConstraints(
                                    minWidth: 48,
                                    minHeight: 48,
                                  ),
                                  tooltip: s.tr(
                                    'Increase text size',
                                    'Perbesar teks',
                                  ),
                                  onPressed: fontScale >= classicFontScaleMax
                                      ? null
                                      : () => _updateSelectedFontScale(
                                          stepClassicFontScale(fontScale, 1),
                                        ),
                                  icon: const Text(
                                    'A+',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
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
                      key: const Key('classic_inline_new_contact_bar'),
                      avatar: const Icon(
                        Icons.person_add_rounded,
                        size: 16,
                        color: Color(0xFFF59E0B),
                      ),
                      label: Text(s.tr('+ New Contact', '+ Kontak baru')),
                      onPressed: _quickCreateContactDialog,
                    ),
                    if (cur?['mode'] == null || cur?['mode'] == 'chat')
                      ActionChip(
                        key: const Key('classic_inline_new_group_bar'),
                        avatar: const Icon(
                          Icons.group_add_rounded,
                          size: 16,
                          color: Colors.white70,
                        ),
                        label: Text(s.tr('+ New Group', '+ Grup baru')),
                        onPressed: _quickCreateGroupDialog,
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
                    autoSplitEnabled: _autoSplitEnabled,
                    onAutoSplitNarration: _handleAutoSplitNarration,
                    pendingCursorOffset: _pendingNarrationCursor,
                    onClearPendingCursor: () =>
                        setState(() => _pendingNarrationCursor = null),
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
                    ClassicDatingLogic.isDatingMode(cur['mode']?.toString()))
                  ClassicDatingEditorPanel(
                    panelUid:
                        (cur['panel_uid'] ??
                                cur['client_uid'] ??
                                '$_selectedIdx')
                            .toString(),
                    panel: cur,
                    cast: _cast,
                    onPatchDoc: _patchSelectedDoc,
                    onChangeSkin: (v) => _patchSelected({'skin': v}),
                  )
                else if (cur != null &&
                    ClassicSearchLogic.isSearchMode(cur['mode']?.toString()))
                  ClassicSearchEditorPanel(
                    panelUid:
                        (cur['panel_uid'] ??
                                cur['client_uid'] ??
                                '$_selectedIdx')
                            .toString(),
                    panel: cur,
                    onPatchDoc: _patchSelectedDoc,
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
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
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
                          OutlinedButton.icon(
                            key: const Key('classic_composer_story_reply_btn'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: _composerStoryReply != null
                                  ? const Color(0xFFFCD34D)
                                  : Colors.white70,
                              side: BorderSide(
                                color: _composerStoryReply != null
                                    ? const Color(0xFFF59E0B)
                                    : Colors.white24,
                              ),
                            ),
                            onPressed: _openComposerStoryReplySheet,
                            icon: const Icon(Icons.reply_rounded, size: 16),
                            label: Text(
                              _composerStoryReply != null
                                  ? 'Story: ${_composerStoryReply!['authorName']}'
                                  : 'Balas Story',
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
                          final copy = ClassicStudioLogic.duplicatePanel(cur);
                          final next = [..._panels];
                          next.insert(_selectedIdx + 1, copy);
                          _commitPanels(next);
                          setState(() => _selectedIdx = _selectedIdx + 1);
                        },
                      ),
                      if (_panels.length > 1) ...[
                        ActionChip(
                          avatar: const Icon(Icons.arrow_back_rounded, size: 16),
                          label: Text(s.tr('Move Left', 'Geser Kiri')),
                          onPressed: _selectedIdx > 0
                              ? () => _moveSlide(-1)
                              : null,
                        ),
                        ActionChip(
                          avatar: const Icon(
                            Icons.arrow_forward_rounded,
                            size: 16,
                          ),
                          label: Text(s.tr('Move Right', 'Geser Kanan')),
                          onPressed: _selectedIdx < _panels.length - 1
                              ? () => _moveSlide(1)
                              : null,
                        ),
                        ActionChip(
                          avatar: const Icon(Icons.delete_outline, size: 16),
                          label: const Text('Hapus Slide'),
                          onPressed: _confirmAndDeleteCurrentSlide,
                        ),
                      ],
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
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFD97706),
            foregroundColor: Colors.white,
          ),
          onPressed: () => Navigator.pop(context, _ctrl.text.trim()),
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}

class _QuickContactDialog extends StatefulWidget {
  const _QuickContactDialog({required this.defaultColor});

  final String defaultColor;

  @override
  State<_QuickContactDialog> createState() => _QuickContactDialogState();
}

class _QuickContactDialogState extends State<_QuickContactDialog> {
  static const List<String> _swatches = [
    '#EA580C',
    '#E11D48',
    '#2563EB',
    '#059669',
    '#7C3AED',
    '#0891B2',
    '#CA8A04',
  ];

  final TextEditingController _nameCtrl = TextEditingController();
  late String _selectedColor = widget.defaultColor;

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Color _hex(String raw) {
    final clean = raw.replaceFirst('#', '');
    return Color(int.parse('FF$clean', radix: 16));
  }

  void _submit() {
    final trimmed = _nameCtrl.text.trim();
    if (trimmed.isEmpty) return;
    Navigator.pop(context, (name: trimmed, color: _selectedColor));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    return AlertDialog(
      backgroundColor: const Color(0xFF141720),
      title: Text(
        s.tr('New Contact', 'Kontak Baru'),
        style: const TextStyle(color: Colors.white, fontSize: 16),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const Key('quick_contact_name_field'),
            controller: _nameCtrl,
            autofocus: true,
            maxLength: 40,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              labelText: s.tr('Contact name', 'Nama kontak'),
              labelStyle: const TextStyle(color: Colors.white70),
              border: const OutlineInputBorder(),
            ),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 8),
          Text(
            s.tr('Avatar color (optional)', 'Warna avatar (opsional)'),
            style: const TextStyle(color: Colors.white60, fontSize: 12),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final hex in _swatches)
                GestureDetector(
                  onTap: () => setState(() => _selectedColor = hex),
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: _hex(hex),
                      shape: BoxShape.circle,
                      border: _selectedColor == hex
                          ? Border.all(color: Colors.white, width: 2.5)
                          : null,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.cancel),
        ),
        FilledButton(
          key: const Key('quick_contact_save_btn'),
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFD97706),
            foregroundColor: Colors.white,
          ),
          onPressed: _submit,
          child: Text(s.tr('Create', 'Buat')),
        ),
      ],
    );
  }
}

class _QuickGroupDialog extends StatefulWidget {
  const _QuickGroupDialog({required this.initialName});

  final String initialName;

  @override
  State<_QuickGroupDialog> createState() => _QuickGroupDialogState();
}

class _QuickGroupDialogState extends State<_QuickGroupDialog> {
  late final TextEditingController _ctrl = TextEditingController(
    text: widget.initialName,
  );

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() {
    final trimmed = _ctrl.text.trim();
    if (trimmed.isEmpty) return;
    Navigator.pop(context, trimmed);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    return AlertDialog(
      backgroundColor: const Color(0xFF141720),
      title: Text(
        s.tr('New Group Chat', 'Grup Chat Baru'),
        style: const TextStyle(color: Colors.white, fontSize: 16),
      ),
      content: TextField(
        key: const Key('quick_group_name_field'),
        controller: _ctrl,
        autofocus: true,
        maxLength: 50,
        style: const TextStyle(color: Colors.white),
        decoration: InputDecoration(
          labelText: s.tr('Group name', 'Nama grup'),
          hintText: s.tr('e.g. Squad Malam', 'mis. Grup Kelas'),
          labelStyle: const TextStyle(color: Colors.white70),
          border: const OutlineInputBorder(),
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.cancel),
        ),
        FilledButton(
          key: const Key('quick_group_save_btn'),
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFD97706),
            foregroundColor: Colors.white,
          ),
          onPressed: _submit,
          child: Text(s.tr('Enable Group', 'Aktifkan Grup')),
        ),
      ],
    );
  }
}
