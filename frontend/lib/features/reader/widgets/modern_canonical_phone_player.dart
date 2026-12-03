import '../../../core/utils/safe_https_url.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:just_audio/just_audio.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/auth_provider.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/theme/app_theme.dart';
import '../../author/modern/modern_document.dart';
import '../../author/modern/modern_editors.dart' show modernAppNames;
import 'app_icons.dart';
import 'modern_story_runtime.dart';

class ModernCanonicalPhonePlayer extends StatefulWidget {
  const ModernCanonicalPhonePlayer({
    super.key,
    required this.seriesId,
    this.episodeId,
    required this.phone,
    required this.script,
    this.characters = const [],
    this.isTestRig = false,
    this.fullScreen = false,
    this.episodeTitle,
    this.onBack,
    this.onReport,
    this.onReaderDocumentLoaded,
  });
  final int seriesId;
  final int? episodeId;
  final Map<String, dynamic> phone, script;
  final List<dynamic> characters;
  final bool isTestRig, fullScreen;
  final String? episodeTitle;
  final VoidCallback? onBack;
  final VoidCallback? onReport;
  final ValueChanged<Map<String, dynamic>>? onReaderDocumentLoaded;
  @override
  State<ModernCanonicalPhonePlayer> createState() =>
      _ModernCanonicalPhonePlayerState();
}

class _ModernCanonicalPhonePlayerState
    extends State<ModernCanonicalPhonePlayer> {
  late ModernStoryRuntime _runtime;
  late Map<String, dynamic> _phone, _apps;
  String _screen = 'lockscreen', _pin = '', _error = '', _readerName = 'Kamu';
  bool _unlocked = false, _ready = false;
  bool _verifyingPin = false;
  bool _progressRestored = false;
  Map<String, dynamic>? _readerDocument;
  int _documentEpoch = 0;
  bool get _needsDocument =>
      !widget.isTestRig &&
      _readerDocument == null &&
      (_phone['has_passcode'] == true || device['has_passcode'] == true) &&
      widget.script.isEmpty;
  String _account = 'guest';
  int _revision = 0;
  final Set<String> _applied = {};
  final Set<String> _openedNotes = {};
  final List<Map<String, dynamic>> _writtenNotes = [],
      _livePosts = [],
      _sentMail = [];
  String _actionScene = '', _actionText = '', _noteCode = '', _gateError = '';
  bool _callConnected = false;
  Timer? _guidedTimer;
  int? _pendingReply;
  int _typedReply = 0;
  final TextEditingController _replyController = TextEditingController();
  String? _pendingPhoto;
  bool get _guided => _runtime.flow['playback'] != 'manual';
  bool _flashlight = false;
  Timer? _saveTimer;
  Timer? _playTimer;
  bool _playingMessage = false;
  String _typingText = '';
  final ScrollController _chatScroll = ScrollController();
  String? _archiveContact;
  String _chatVariant = '';
  bool _showArchive = false;
  final AudioPlayer _audio = AudioPlayer();
  Map<String, dynamic> get device => modernMap(_phone['device']);
  List<Map<String, dynamic>> get cast {
    final fromPhone = modernCast(_phone['characters']);
    final fromWidget = modernCast(widget.characters);
    if (fromPhone.isEmpty) return fromWidget;
    if (fromWidget.isEmpty) return fromPhone;
    final seen = <String>{
      for (final c in fromPhone) '${c['id'] ?? c['name'] ?? ''}',
    };
    return [
      ...fromPhone,
      for (final c in fromWidget)
        if (!seen.contains('${c['id'] ?? c['name'] ?? ''}')) c,
    ];
  }

  String get owner {
    final value = '${device['owner'] ?? _phone['phone_owner'] ?? ''}';
    final resolved = _name(value);
    if (resolved.isEmpty || resolved.startsWith('cast_')) {
      final ownerCast =
          cast.where((c) => c['role'] == 'owner').firstOrNull ??
          cast.firstOrNull;
      final fallback = '${ownerCast?['name'] ?? ''}'.trim();
      return fallback.isNotEmpty ? fallback : 'Pemilik HP';
    }
    return resolved;
  }

  String _name(dynamic id) {
    final key = '${id ?? ''}';
    if (key == 'me') return owner;
    if (key == 'them') {
      final contact = _runtime.current['contact'];
      return contact == 'them' || contact == null ? 'Kontak' : _name(contact);
    }
    final item = cast
        .where((c) => c['id'] == key || c['name'] == key)
        .firstOrNull;
    return '${item?['name'] ?? key}';
  }

  String _text(dynamic raw) => '${raw ?? ''}'
      .replaceAll('{{reader_name}}', _readerName)
      .replaceAll('{{name}}', _readerName);
  String get clock => modernClock(device['start_minute'] ?? 0);
  bool get dark => device['appearance'] == 'dark';
  Color get background =>
      dark ? const Color(0xFF111114) : const Color(0xFFF2F2F7);
  Color get foreground => dark ? Colors.white : const Color(0xFF161619);
  String get storageKey =>
      'modern_graph_v2_${Uri.encodeComponent(_account)}_${widget.seriesId}_${widget.episodeId ?? 0}_$_revision';
  @override
  void initState() {
    super.initState();
    _initialize();
  }

  void _initialize() {
    _progressRestored = false;
    _documentEpoch++;
    _readerDocument = null;
    _saveTimer?.cancel();
    _playTimer?.cancel();
    _guidedTimer?.cancel();
    _playingMessage = false;
    _typingText = '';
    _readerName = 'Kamu';
    _pin = '';
    _error = '';
    _applied.clear();
    final document = ModernDocument.fromLegacy(widget.phone, widget.script);
    _phone = document.phone;
    _apps = modernCopy(_phone['apps']);
    _openedNotes.clear();
    _writtenNotes.clear();
    _livePosts.clear();
    _sentMail.clear();
    _actionScene = '';
    _callConnected = false;
    final ownerId = '${modernMap(modernMap(_phone['characters'])['owner'])['id'] ?? ''}';
    _runtime = ModernStoryRuntime(document.script, ownerId: ownerId);
    _revision =
        (widget.script['revision'] as num?)?.toInt() ??
        (widget.phone['revision'] as num?)?.toInt() ??
        0;
    _unlocked =
        '${device['passcode'] ?? ''}'.isEmpty &&
        _phone['has_passcode'] != true &&
        device['has_passcode'] != true;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    var account = 'guest';
    try {
      account =
          context.watch<AuthProvider>().user?['id']?.toString() ?? 'guest';
    } catch (_) {}
    if (_ready && account == _account) return;
    if (_ready) {
      _initialize();
      _screen = 'lockscreen';
      _applied.clear();
    }
    _account = account;
    _ready = true;
    unawaited(_restore());
  }

  @override
  void didUpdateWidget(covariant ModernCanonicalPhonePlayer old) {
    super.didUpdateWidget(old);
    final changed =
        jsonEncode(old.phone) != jsonEncode(widget.phone) ||
        jsonEncode(old.script) != jsonEncode(widget.script);
    final matchesVerified =
        _readerDocument != null &&
        jsonEncode(widget.phone) == jsonEncode(_readerDocument!['phone']) &&
        jsonEncode(widget.script) == jsonEncode(_readerDocument!['script']);
    if (old.seriesId != widget.seriesId ||
        old.episodeId != widget.episodeId ||
        changed && !matchesVerified) {
      _initialize();
      _screen = 'lockscreen';
      _applied.clear();
      unawaited(_restore());
    }
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    _playTimer?.cancel();
    _guidedTimer?.cancel();
    _chatScroll.dispose();
    _replyController.dispose();
    if (!widget.isTestRig) unawaited(_persist());
    _audio.dispose();
    super.dispose();
  }

  Future<void> _restore() async {
    // A remembered PIN flag cannot stand in for the document withheld by the
    // server. Restore story progress only after this session verifies the PIN.
    if (widget.isTestRig || _needsDocument) return;
    final epoch = _documentEpoch;
    try {
      final prefs = await SharedPreferences.getInstance();
      var state = modernMap(prefs.getString(storageKey));
      if (state.isEmpty && _account != 'guest') {
        final res = await ApiService.get(
          ApiEndpoints.modernProgressById(
            widget.seriesId,
            widget.episodeId ?? 0,
          ),
        );
        final remote = modernMap(modernMap(res.payload)['au_state']);
        if (remote['revision'] == _revision) state = remote;
      }
      if (!mounted || epoch != _documentEpoch) return;
      if (state['revision'] == _revision &&
          _runtime.restore(state['flow_state'])) {
        setState(() {
          final savedScreen = '${state['phone_screen'] ?? 'home'}';
          if (_readerDocument == null ||
              !['lockscreen', 'passcode'].contains(savedScreen)) {
            _screen = savedScreen;
          }
          _unlocked = _readerDocument != null || state['pin_unlocked'] == true;
          _readerName =
              '${state['reader_name'] ?? modernMap(state['flow_state'])['reader_name'] ?? 'Kamu'}';
          final effects = modernMap(state['flow_state'])['apps'];
          if (effects is Map) {
            _restoreAppEffects(effects);
          } else if (state['apps'] is Map) {
            _apps = modernCopy(state['apps']);
          }
          _applied.addAll(
            modernList(
              state['applied'] ?? modernMap(state['flow_state'])['applied'],
            ).map((v) => '$v'),
          );
        });
      }
    } catch (_) {
    } finally {
      if (mounted && epoch == _documentEpoch) _progressRestored = true;
    }
  }

  void _save() {
    if (widget.isTestRig || _needsDocument) return;
    _saveTimer?.cancel();
    _saveTimer = Timer(
      const Duration(milliseconds: 500),
      () => unawaited(_persist()),
    );
  }

  Future<void> _persist() async {
    if (widget.isTestRig || _needsDocument || !_progressRestored) return;
    final allScenes = _runtime.scenes;
    final totalScenes = allScenes.isEmpty ? 1 : allScenes.length;
    final currentIdx = allScenes.indexWhere((s) => s['id'] == _runtime.sceneId);
    final progressPercent = _runtime.finished
        ? 100.0
        : (((currentIdx >= 0 ? currentIdx : 0) + 1) / totalScenes * 100.0)
              .clamp(5.0, 99.0);
    final state = {
      'mode': 'modern',
      'revision': _revision,
      'progress_percent': progressPercent,
      'flow_state': {
        ..._runtime.snapshot(),
        'apps': {
          'opened_notes': _openedNotes.toList(),
          'written_notes': _writtenNotes,
          'posts': _livePosts,
          'sent_mail': _sentMail,
        },
        'applied': _applied.toList(),
        'reader_name': _readerName,
      },
      'phone_screen': _screen,
      'active_app': _screen,
      'pin_unlocked': _unlocked,
      'reader_name': _readerName,
      'apps': _apps,
      'applied': _applied.toList(),
    };
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(storageKey, jsonEncode(state));
      if (_account != 'guest' && (widget.episodeId ?? 0) > 0) {
        await ApiService.put(
          ApiEndpoints.modernProgressById(
            widget.seriesId,
            widget.episodeId!,
          ),
          body: state,
        );
      }
    } catch (_) {}
  }

  Future<void> _unlock() async {
    if (_verifyingPin) return;
    _verifyingPin = true;
    final epoch = _documentEpoch;
    final expected = '${device['passcode'] ?? ''}';
    bool valid = widget.isTestRig && (_pin == expected || expected.isEmpty);
    Map<String, dynamic>? readerDocument;
    var message = 'PIN belum cocok. Periksa petunjuk lalu coba lagi.';
    if (!widget.isTestRig) {
      try {
        final res = await ApiService.post(
          ApiEndpoints.verifyPasscode(widget.seriesId),
          body: {'passcode': _pin, 'episode_id': widget.episodeId},
        );
        final payload = modernMap(res.payload);
        final document = modernMap(payload['reader_document']);
        final complete = document['phone'] is Map && document['script'] is Map;
        valid =
            res.success &&
            payload['valid'] == true &&
            (complete || !_needsDocument);
        if (valid && complete) readerDocument = document;
        if (payload['valid'] == true && !valid) {
          message = 'Cerita belum berhasil dimuat. Coba lagi.';
        } else if (!res.success) {
          message = res.message.isNotEmpty
              ? res.message
              : 'Cerita belum berhasil dimuat. Coba lagi.';
        }
      } catch (_) {
        message = 'Cerita gagal dimuat. Periksa koneksi lalu coba lagi.';
      }
    }
    _verifyingPin = false;
    if (!mounted || epoch != _documentEpoch) return;
    setState(() {
      if (valid) {
        if (readerDocument != null) {
          _readerDocument = readerDocument;
          _phone = modernCopy(readerDocument['phone']);
          _apps = modernCopy(_phone['apps']);
          final ownerId = '${modernMap(modernMap(_phone['characters'])['owner'])['id'] ?? ''}';
          _runtime = ModernStoryRuntime(
            modernMap(readerDocument['script']),
            ownerId: ownerId,
          );
          _revision =
              (modernMap(readerDocument['script'])['revision'] as num?)
                  ?.toInt() ??
              0;
        }
        _unlocked = true;
        _screen = 'home';
        _error = '';
      } else {
        _error = message;
      }
      _pin = '';
    });
    if (valid && readerDocument != null) {
      widget.onReaderDocumentLoaded?.call(readerDocument);
      await _restore();
    }
    _save();
  }

  void _open(String app) {
    if (!_unlocked) {
      setState(() => _screen = 'passcode');
      return;
    }
    if (modernAppHidden(_phone, app)) return;
    if (modernAppStatus(_phone, app) == 'locked') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Aplikasi ini terkunci dalam cerita. Lanjutkan adegan yang tersedia.',
          ),
        ),
      );
      return;
    }
    final aliases = {
      'messages': 'chat',
      'whatsapp': 'chat',
      'line': 'chat',
      'kakao': 'chat',
      'kakaotalk': 'chat',
      'imessage': 'chat',
      'x': 'social',
      'safari': 'browser',
      'settings': 'settings',
    };
    final selectedApp = app;
    app = aliases[app] ?? app;
    if (app == 'chat') {
      _chatVariant =
          [
            'whatsapp',
            'line',
            'kakao',
            'kakaotalk',
            'imessage',
          ].contains(selectedApp)
          ? selectedApp
          : '${device['chat_app'] ?? 'whatsapp'}';
    }
    setState(() {
      _screen = app;
      _archiveContact = null;
      _showArchive = false;
      if (app == 'chat') _applyScene();
    });
    _save();
    _scheduleGuided();
  }

  void _advance() {
    if (_playingMessage) return;
    final next = _runtime.pendingTarget != null
        ? _runtime.responses.firstOrNull
        : (!_runtime.allMessagesShown
              ? _runtime.messages[_runtime.messageIndex]
              : null);
    final delay = ((next?['delay_ms'] as num?)?.toInt() ?? 0).clamp(0, 60000);
    final drafts = modernList(next?['drafts']).map(_text).toList();
    void finish() {
      if (!mounted) return;
      setState(() {
        _playingMessage = false;
        _typingText = '';
        _runtime.reveal();
        _applyScene();
      });
      _save();
      _scrollChat();
      _scheduleGuided();
    }

    if (delay == 0 && drafts.isEmpty) {
      finish();
      return;
    }
    setState(() {
      _playingMessage = true;
      _typingText = drafts.isEmpty ? 'Sedang mengetik...' : drafts.first;
    });
    var draftIndex = 0;
    void playDraft() {
      if (!mounted) return;
      if (draftIndex >= drafts.length) {
        _playTimer = Timer(Duration(milliseconds: delay), finish);
        return;
      }
      setState(() => _typingText = drafts[draftIndex]);
      _playTimer = Timer(const Duration(milliseconds: 700), () {
        if (!mounted) return;
        setState(() => _typingText = 'Menghapus draf...');
        _playTimer = Timer(const Duration(milliseconds: 250), () {
          draftIndex++;
          playDraft();
        });
      });
    }

    playDraft();
  }

  void _scrollChat() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _chatScroll.hasClients) {
        _chatScroll.animateTo(
          _chatScroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _choose(int index) {
    if (_guided) {
      setState(() {
        _pendingReply = index;
        _typedReply = 0;
        _replyController.clear();
      });
      _scrollChat();
      return;
    }
    _commitChoice(index);
  }

  void _commitChoice(int index) {
    setState(() {
      final replyText = _replyController.text;
      _replyController.clear();
      _pendingReply = null;
      _typedReply = 0;
      _runtime.choose(index, replyText: replyText);
      _applyScene();
    });
    _save();
  }

  void _scheduleGuided() {
    _guidedTimer?.cancel();
    if (!_guided ||
        _screen != 'chat' ||
        _showArchive ||
        _playingMessage ||
        _pendingReply != null ||
        _runtime.finished) {
      return;
    }
    final available =
        !_runtime.allMessagesShown || _runtime.pendingTarget != null;
    if (!available) return;
    _guidedTimer = Timer(const Duration(milliseconds: 650), () {
      if (mounted && _screen == 'chat' && !_showArchive) _advance();
    });
  }

  Widget _guidedComposer() {
    final index = _pendingReply;
    final choice = index == null ? null : _runtime.choices[index];
    final text = _text(choice?['text']);
    final input = Row(
      children: [
        if (index != null)
          IconButton(
            tooltip: 'Batalkan draf',
            onPressed: () => setState(() => _pendingReply = null),
            icon: const Icon(Icons.close, size: 17),
          ),
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
            decoration: BoxDecoration(
              color: dark ? const Color(0xFF33343A) : Colors.white,
              borderRadius: BorderRadius.circular(20),
            ),
            child: TextField(
              key: const Key('modern_reply_input'),
              controller: _replyController,
              enabled: index != null,
              style: TextStyle(fontSize: 13, color: foreground),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                hintText: index == null
                    ? 'Pilih balasan untuk mulai mengetik'
                    : 'Ketik balasanmu',
              ),
              onChanged: (value) => setState(
                () => _typedReply = value.trim().isEmpty ? 0 : value.length,
              ),
              onSubmitted: (value) {
                if (index != null && value.trim().isNotEmpty) {
                  _commitChoice(index);
                  _scheduleGuided();
                }
              },
            ),
          ),
        ),
        const SizedBox(width: 6),
        IconButton(
          key: const Key('modern_send_reply'),
          tooltip: 'Kirim balasan',
          style: IconButton.styleFrom(
            backgroundColor: index != null && _typedReply > 0
                ? const Color(0xFF007AFF)
                : Colors.grey.withValues(alpha: .3),
            foregroundColor: Colors.white,
          ),
          onPressed: index != null && _typedReply > 0
              ? () {
                  _commitChoice(index);
                  _scheduleGuided();
                }
              : null,
          icon: const Icon(Icons.arrow_upward, size: 19),
        ),
      ],
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF202125) : const Color(0xFFE2E5EA),
        border: Border(
          top: BorderSide(color: foreground.withValues(alpha: .1)),
        ),
      ),
      child: Column(
        children: [
          input,
          if (index != null) ...[
            const SizedBox(height: 10),
            for (final row in ['qwertyuiop', 'asdfghjkl', 'zxcvbnm'])
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final letter in row.split(''))
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: _keyboardKey(letter, text.length),
                      ),
                    ),
                ],
              ),
            Row(
              children: [
                const Spacer(),
                Expanded(
                  flex: 5,
                  child: Padding(
                    padding: const EdgeInsets.all(3),
                    child: FilledButton.tonal(
                      key: const Key('modern_keyboard_space'),
                      onPressed: () => _typeGuidedReply(text),
                      child: const Text('spasi'),
                    ),
                  ),
                ),
                const Spacer(),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _keyboardKey(String letter, int length) => Material(
    color: dark ? const Color(0xFF55565D) : Colors.white,
    borderRadius: BorderRadius.circular(5),
    child: InkWell(
      onTap: () =>
          _typeGuidedReply(_text(_runtime.choices[_pendingReply!]['text'])),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Text(
          letter,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 16),
        ),
      ),
    ),
  );

  void _typeGuidedReply(String text) {
    setState(() {
      _typedReply = (_typedReply + 1).clamp(0, text.length);
      _replyController.text = text.substring(0, _typedReply);
      _replyController.selection = TextSelection.collapsed(
        offset: _replyController.text.length,
      );
    });
  }

  Map<String, dynamic> _sceneMail() {
    final scene = _runtime.current;
    final raw = _apps['mail'];
    final messages = modernList(raw is List ? raw : modernMap(raw)['messages']);
    final reference =
        messages
            .map(modernMap)
            .where((m) => m['id'] == scene['mail_id'])
            .firstOrNull ??
        <String, dynamic>{};
    return {
      ...reference,
      ...modernMap(scene['mail']),
      if (scene['action'] != null) 'direction': scene['action'],
    };
  }

  void _applyScene() {
    final scene = _runtime.current;
    final key = _runtime.sceneId;
    if (_actionScene != key) {
      _actionScene = key;
      _actionText =
          '${scene['post_text'] ?? scene['note_text'] ?? _sceneMail()['body'] ?? ''}';
      _noteCode = '';
      _gateError = '';
      _callConnected = false;
      _pendingReply = null;
      _pendingPhoto = null;
    }
    if (_applied.contains(key) || !_runtime.allMessagesShown) return;
    if (['bank', 'youtube', 'shopee'].contains(_runtime.type)) {
      final app = _runtime.type;
      final existing = modernMap(_apps[app]);
      existing['events'] = [
        ...modernList(existing['events']),
        {
          'title': scene['title'] ?? modernAppNames[app],
          'body': scene['text'] ?? scene['content'] ?? '',
          if (scene['video_url'] != null) 'video_url': scene['video_url'],
        },
      ];
      _apps[app] = existing;
      _screen = app;
      _applied.add(key);
    }
    if (_runtime.type == 'open_instagram') {
      _screen = 'instagram';
      _applied.add(key);
    }
  }

  void _rebuildRuntimeApps() {
    _apps = modernCopy(_phone['apps']);
    _apps['notes'] = [
      for (final raw in [...modernList(_apps['notes']), ..._writtenNotes])
        {
          ...modernMap(raw),
          if (_openedNotes.contains('${modernMap(raw)['id']}')) 'locked': false,
        },
    ];
    final social = modernMap(_apps['social']);
    social['posts'] = [...modernList(social['posts']), ..._livePosts];
    _apps['social'] = social;
    final mail = _apps['mail'];
    if (mail is List || mail == null) {
      _apps['mail'] = [...modernList(mail), ..._sentMail];
    } else {
      final map = modernMap(mail);
      map['messages'] = [...modernList(map['messages']), ..._sentMail];
      _apps['mail'] = map;
    }
  }

  void _restoreAppEffects(dynamic raw) {
    final appState = modernMap(raw);
    _openedNotes
      ..clear()
      ..addAll(modernList(appState['opened_notes']).map((v) => '$v'));
    _writtenNotes
      ..clear()
      ..addAll(modernList(appState['written_notes']).map(modernCopy));
    _livePosts
      ..clear()
      ..addAll(modernList(appState['posts']).map(modernCopy));
    _sentMail
      ..clear()
      ..addAll(modernList(appState['sent_mail']).map(modernCopy));
    _rebuildRuntimeApps();
  }

  bool _acceptAction(String value) {
    final accepted = _runtime.acceptGate(value);
    if (!accepted) {
      setState(
        () => _gateError = _runtime.type == 'note_unlock'
            ? 'Kata pembuka belum cocok.'
            : 'Selesaikan tindakan ini terlebih dahulu.',
      );
      return false;
    }
    final scene = _runtime.current;
    final id = _runtime.sceneId;
    setState(() {
      _gateError = '';
      final item = {
        'id': id,
        'title': scene['title'] ?? 'Catatan',
        'body': value,
        'text': value,
        'name': owner,
      };
      if (_runtime.type == 'write_note') {
        _writtenNotes.removeWhere((n) => n['id'] == id);
        _writtenNotes.add(item);
      }
      if (_runtime.type == 'post_on_x') {
        _livePosts.removeWhere((n) => n['id'] == id);
        _livePosts.add(item);
        _runtime.history.add({
          'id': '$id:post',
          'scene_id': id,
          'sender': 'me',
          'text': value,
          'kind': 'post_on_x',
        });
      }
      if (_runtime.type == 'note_unlock') {
        final noteId = '${scene['note_id'] ?? id}';
        _openedNotes.add(noteId);
        if (scene['note_text'] != null) {
          _writtenNotes.add({
            'id': noteId,
            'title': scene['title'] ?? 'Catatan',
            'body': scene['note_text'],
          });
        }
      }
      if (_runtime.type == 'mail' && _sceneMail()['direction'] == 'send') {
        _sentMail.removeWhere((m) => m['id'] == id);
        _sentMail.add({
          ...modernMap(scene['mail']),
          'id': id,
          'body': value,
          'direction': 'send',
        });
      }
      if (_runtime.type == 'send_photo') {
        _runtime.history.add({
          'id': '$id:photo',
          'scene_id': id,
          'sender': 'me',
          'media_url': value,
          'text': '',
        });
      }
      _rebuildRuntimeApps();
    });
    _save();
    _scheduleGuided();
    return true;
  }

  Future<void> _restart() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Mulai cerita dari awal?'),
        content: const Text(
          'Pilihan dan progres pada perangkat ini akan diulang.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Mulai ulang'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _initialize();
      _applied.clear();
      _screen = 'lockscreen';
    });
    _save();
  }

  bool get _wallpaperScreen =>
      ['home', 'lockscreen', 'passcode'].contains(_screen);
  @override
  Widget build(BuildContext context) {
    final appTokens = AppTheme.tokensOf(context);
    final wallpaper = modernList(device['wallpapers']).firstOrNull;
    final phoneTheme = ThemeData(
      brightness: dark ? Brightness.dark : Brightness.light,
      colorSchemeSeed: const Color(0xFF007AFF),
      fontFamily: '.SF Pro Text',
      platform: TargetPlatform.iOS,
      useMaterial3: true,
    );
    final display = Stack(
      children: [
        Positioned.fill(child: ColoredBox(color: background)),
        if (_wallpaperScreen)
          Positioned.fill(
            child: wallpaper is String && wallpaper.isNotEmpty
                ? Image.network(
                    wallpaper,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) =>
                        const CustomPaint(painter: _ModernWallpaperPainter()),
                  )
                : const CustomPaint(painter: _ModernWallpaperPainter()),
          ),
        Column(
          children: [
            _statusbar(),
            Expanded(child: _surface()),
            GestureDetector(
              onTap: () {
                if (_screen == 'lockscreen') {
                  setState(() => _screen = _unlocked ? 'home' : 'passcode');
                } else {
                  _open('home');
                }
              },
              child: Container(
                key: const Key('modern_home_indicator'),
                height: 25,
                color: _wallpaperScreen ? Colors.transparent : background,
                alignment: Alignment.center,
                child: Container(
                  width: 110,
                  height: 5,
                  decoration: BoxDecoration(
                    color: _wallpaperScreen
                        ? Colors.white.withValues(alpha: .9)
                        : foreground.withValues(alpha: .7),
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
    final phone = Container(
      key: const Key('modern_phone_frame'),
      margin: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF151923),
        borderRadius: BorderRadius.circular(48),
        border: Border.all(color: const Color(0xFF303646), width: 5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .12),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
          BoxShadow(
            color: Colors.white.withValues(alpha: .7),
            blurRadius: 1,
            offset: const Offset(0, -1),
          ),
        ],
      ),
      child: ClipRRect(
        key: const Key('modern_phone_screen'),
        borderRadius: BorderRadius.circular(43),
        child: display,
      ),
    );
    return Theme(
      data: phoneTheme,
      child: DefaultTextStyle(
        style: TextStyle(
          color: foreground,
          fontSize: 14,
          fontFamily: device['font_family'] == 'lora'
              ? 'Fraunces'
              : '.SF Pro Text',
        ),
        child: ColoredBox(
          color: appTokens.background,
          child: SafeArea(
            top: widget.fullScreen,
            bottom: widget.fullScreen,
            child: Column(
              children: [
                if (!widget.isTestRig &&
                    (widget.fullScreen || widget.onBack != null))
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 4, 10, 0),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 96,
                          child: TextButton.icon(
                            key: const Key('modern_reader_back'),
                            onPressed: widget.onBack ?? () => _open('home'),
                            style: TextButton.styleFrom(
                              minimumSize: const Size(44, 44),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              foregroundColor: appTokens.textPrimary,
                            ),
                            icon: const Icon(Icons.arrow_back, size: 18),
                            label: const Text('Kembali', maxLines: 1),
                          ),
                        ),
                        Expanded(
                          child: Column(
                            children: [
                              Text(
                                widget.episodeTitle ??
                                    modernMap(
                                      _phone['meta'],
                                    )['title']?.toString() ??
                                    'AU Modern',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: appTokens.textPrimary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                'Ponsel cerita',
                                style: TextStyle(
                                  color: appTokens.textSecondary,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (widget.onReport != null)
                          IconButton(
                            tooltip: 'Laporkan episode',
                            onPressed: widget.onReport,
                            color: appTokens.textPrimary,
                            icon: const Icon(Icons.flag_outlined, size: 20),
                          ),
                        IconButton(
                          tooltip: 'Mulai ulang',
                          onPressed: _restart,
                          constraints: const BoxConstraints(
                            minWidth: 44,
                            minHeight: 44,
                          ),
                          color: appTokens.textPrimary,
                          icon: const Icon(Icons.restart_alt, size: 20),
                        ),
                      ],
                    ),
                  ),
                if (widget.isTestRig)
                  Container(
                    color: appTokens.surface,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 3,
                    ),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'TEST RIG',
                          style: TextStyle(
                            color: appTokens.textSecondary,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.2,
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            setState(() {
                              _unlocked = true;
                              _screen = 'home';
                            });
                          },
                          style: TextButton.styleFrom(
                            foregroundColor: appTokens.textPrimary,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          child: const Text('BYPASS PIN'),
                        ),
                        IconButton(
                          tooltip: 'Mulai ulang',
                          onPressed: _restart,
                          color: appTokens.textPrimary,
                          icon: const Icon(Icons.restart_alt),
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: 414,
                        maxHeight: 820,
                      ),
                      child: phone,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _statusbar() {
    final color = _wallpaperScreen ? Colors.white : foreground;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
      child: Row(
        children: [
          SizedBox(
            width: 58,
            child: Text(
              clock,
              style: TextStyle(
                color: color,
                fontFamily: '.SF Pro Text',
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
          const Spacer(),
          Container(
            width: device['frame'] == 'android' ? 10 : 88,
            height: device['frame'] == 'android' ? 10 : 27,
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(22),
            ),
          ),
          const Spacer(),
          Icon(Icons.signal_cellular_alt, size: 17, color: color),
          const SizedBox(width: 5),
          Icon(Icons.wifi, size: 16, color: color),
          const SizedBox(width: 6),
          Container(
            width: 22,
            height: 11,
            padding: const EdgeInsets.all(1.5),
            decoration: BoxDecoration(
              border: Border.all(color: color.withValues(alpha: .65), width: 1),
              borderRadius: BorderRadius.circular(3),
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(1),
              ),
            ),
          ),
          Container(width: 2, height: 5, color: color.withValues(alpha: .65)),
        ],
      ),
    );
  }

  Widget _surface() {
    if (_screen == 'lockscreen') return _lock();
    if (_screen == 'passcode') return _passcode();
    if (_screen == 'home') return _home();
    if (_runtime.finished && _screen == 'chat') return _ending();
    if (_screen == 'chat') return _chat();
    if (_screen == 'settings') return _settings();
    return _application(_screen);
  }

  Widget _header(String title) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
    child: Row(
      children: [
        IconButton(
          tooltip: 'Home',
          onPressed: () => _open('home'),
          icon: const Icon(Icons.chevron_left),
        ),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
          ),
        ),
        if (widget.onBack != null && !widget.fullScreen)
          IconButton(
            tooltip: 'Keluar pembaca',
            onPressed: widget.onBack,
            icon: const Icon(Icons.close),
          ),
      ],
    ),
  );
  Widget _lock() => GestureDetector(
    onTap: () => setState(() => _screen = _unlocked ? 'home' : 'passcode'),
    child: Container(
      width: double.infinity,
      color: Colors.transparent,
      child: widget.isTestRig
          ? LayoutBuilder(
              builder: (context, constraints) {
                final shortPreview =
                    constraints.maxHeight < 450 ||
                    MediaQuery.textScalerOf(context).scale(14) > 19;
                if (shortPreview) {
                  return SingleChildScrollView(
                    child: _lockContents(scrollable: true),
                  );
                }
                return _lockContents();
              },
            )
          : _lockContents(),
    ),
  );

  Widget _lockContents({bool scrollable = false}) => Column(
    children: [
      const SizedBox(height: 34),
      Text(
        '${device['start_date'] ?? ''}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: Color(0xFFE8E7FB),
          fontFamily: '.SF Pro Text',
          fontSize: 18,
          fontWeight: FontWeight.w500,
        ),
      ),
      const SizedBox(height: 4),
      LayoutBuilder(
        builder: (context, bounds) => Text(
          clock,
          style: TextStyle(
            color: const Color(0xFFE9E7FB),
            fontFamily: '.SF Pro Text',
            fontSize: (bounds.maxWidth * .235).clamp(60, 100),
            fontWeight: FontWeight.w300,
            letterSpacing: -4,
            height: 1.12,
          ),
        ),
      ),
      const SizedBox(height: 10),
      Text(
        '${device['name'] ?? 'HP $owner'}',
        style: const TextStyle(color: Colors.white70, fontSize: 11),
      ),
      if (scrollable) const SizedBox(height: 24) else const Spacer(),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(25),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
            child: Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: const Color(0xFFE9ECFF).withValues(alpha: .80),
                border: Border.all(color: Colors.white.withValues(alpha: .8)),
                borderRadius: BorderRadius.circular(25),
              ),
              child: Row(
                children: [
                  const AppIcon(appKey: 'whatsapp', size: 38),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                _name(_runtime.current['contact']).isEmpty
                                    ? 'Pesan'
                                    : _name(_runtime.current['contact']),
                                style: const TextStyle(
                                  color: Color(0xFF161923),
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            const Text(
                              'sekarang',
                              style: TextStyle(
                                color: Color(0xFF576071),
                                fontSize: 9,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _text(
                            _runtime.messages.firstOrNull?['text'] ??
                                'Buka ponsel untuk melanjutkan cerita',
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF252A37),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 28),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 30),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _lockShortcut(
              _flashlight ? Icons.flashlight_on : Icons.flashlight_on_outlined,
              () => setState(() => _flashlight = !_flashlight),
            ),
            const Expanded(
              child: Text(
                'Ketuk untuk membuka',
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: Colors.white70, fontSize: 11),
              ),
            ),
            _lockShortcut(Icons.camera_alt_outlined, () {
              if (_unlocked) {
                _open('camera');
              } else {
                setState(() => _screen = 'passcode');
              }
            }),
          ],
        ),
      ),
      const SizedBox(height: 12),
    ],
  );
  Widget _lockShortcut(IconData icon, VoidCallback onPressed) => IconButton(
    onPressed: onPressed,
    style: IconButton.styleFrom(
      backgroundColor: Colors.white.withValues(alpha: .13),
      side: BorderSide(color: Colors.white.withValues(alpha: .2)),
      padding: const EdgeInsets.all(13),
    ),
    icon: Icon(icon, color: Colors.white, size: 22),
  );

  Widget _passcode() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact =
            constraints.maxHeight < 640 ||
            MediaQuery.sizeOf(context).height < 720;
        return ListView(
      padding: EdgeInsets.all(compact ? 12 : 24),
      children: [
        SizedBox(height: compact ? 0 : 30),
        Center(
          child: Text(
            'Masukkan Kode Sandi',
            style: TextStyle(
              fontSize: compact ? 18 : 20,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        SizedBox(height: compact ? 8 : 20),
        if ('${device['passcode_clue'] ?? _phone['passcode_clue'] ?? ''}'
            .isNotEmpty)
          Text(
            '${device['passcode_clue'] ?? _phone['passcode_clue']}',
            textAlign: TextAlign.center,
          ),
        if (!widget.isTestRig)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'Progres tersimpan di perangkat ini. Masukkan PIN untuk memuat cerita dan melanjutkan bacaanmu.',
              textAlign: TextAlign.center,
            ),
          ),
        Center(
          child: Text(
            '•' * _pin.length,
            style: TextStyle(fontSize: compact ? 24 : 28, letterSpacing: 8),
          ),
        ),
        if (_error.isNotEmpty)
          Text(_error, style: const TextStyle(color: Colors.redAccent)),
        SizedBox(height: compact ? 8 : 20),
        Center(
          child: SizedBox(
            width: compact ? 198 : 260,
            child: GridView.count(
              crossAxisCount: 3,
              childAspectRatio: compact ? 1.22 : 1,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                for (final digit in [
                  '1',
                  '2',
                  '3',
                  '4',
                  '5',
                  '6',
                  '7',
                  '8',
                  '9',
                  '',
                  '0',
                  'back',
                ])
                  Padding(
                    padding: EdgeInsets.all(compact ? 5 : 7),
                    child: digit.isEmpty
                        ? const SizedBox()
                        : FilledButton.tonal(
                            onPressed: () {
                              if (digit == 'back') {
                                setState(
                                  () => _pin = _pin.isEmpty
                                      ? ''
                                      : _pin.substring(0, _pin.length - 1),
                                );
                                return;
                              }
                              setState(() => _pin += digit);
                              final length =
                                  '${device['passcode'] ?? ''}'.isNotEmpty
                                  ? '${device['passcode']}'.length
                                  : (_phone['passcode_length'] as num?)
                                            ?.toInt() ??
                                        4;
                              if (!_verifyingPin && _pin.length >= length) {
                                unawaited(_unlock());
                              }
                            },
                            style: FilledButton.styleFrom(
                              shape: const CircleBorder(),
                            ),
                            child: digit == 'back'
                                ? const Icon(Icons.backspace_outlined)
                                : Text(
                                    digit,
                                    style: const TextStyle(fontSize: 25),
                                  ),
                          ),
                  ),
              ],
            ),
          ),
        ),
        TextButton(
          onPressed: () => setState(() => _screen = 'lockscreen'),
          child: const Text('Batal'),
        ),
      ],
    );
      },
    );
  }

  Widget _glass(Widget child) => ClipRRect(
    borderRadius: BorderRadius.circular(24),
    child: BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
      child: Container(
        decoration: BoxDecoration(
          color: (dark ? Colors.black : Colors.white).withValues(alpha: 0.56),
          border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
          borderRadius: BorderRadius.circular(24),
        ),
        child: child,
      ),
    ),
  );
  Widget _home() {
    final layout = modernMap(device['home_screen']);
    final widgets = modernList(layout['widgets'])
        .whereType<String>()
        .where(
          (id) =>
              !modernAppHidden(_phone, id) &&
              modernAppStatus(_phone, id) != 'locked',
        )
        .toList();
    final defaults = [
      'chat',
      ..._apps.keys.where((k) => k != 'chat'),
      'settings',
    ];
    final home =
        (layout.containsKey('apps')
                ? modernList(layout['apps'])
                : defaults.take(12).toList())
            .map((e) => '$e')
            .where((id) => !modernAppHidden(_phone, id))
            .toList();
    final dock =
        (layout.containsKey('dock')
                ? modernList(layout['dock'])
                : ['phone', 'chat', 'browser', 'music'])
            .map((e) => '$e')
            .where((id) => !modernAppHidden(_phone, id))
            .toList();
    final used = <String>{};
    String appIdentity(String id) => id == 'chat'
        ? '${device['chat_app'] ?? 'whatsapp'}'
        : const {
                'messages': 'imessage',
                'x': 'social',
                'safari': 'browser',
                'kakaotalk': 'kakao',
              }[id] ??
              id;
    dock.removeWhere((id) => !used.add(appIdentity(id)));
    home.removeWhere((id) => !used.add(appIdentity(id)));
    final scaledAppLabel = MediaQuery.textScalerOf(context).scale(11);
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(18),
            children: [
              if (widgets.isNotEmpty)
                LayoutBuilder(
                  builder: (context, constraints) => Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final raw in widgets)
                        SizedBox(
                          width: (constraints.maxWidth - 8) / 2,
                          child: _homeWidget(raw),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 16),
              GridView(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 4,
                  childAspectRatio: .75,
                  mainAxisExtent: widget.isTestRig && scaledAppLabel > 16
                      ? 56 + scaledAppLabel * 1.3
                      : null,
                  mainAxisSpacing: 18,
                  crossAxisSpacing: 8,
                ),
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                children: home.map((id) => _appIcon(id)).toList(),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: _glass(
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: dock.map((id) => _appIcon(id, label: false)).toList(),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _homeWidget(String id) {
    final weather = modernMap(_apps['weather']);
    final temperature = [
      weather['temperature'],
      device['weather_temp'],
    ].where((value) => value != null && '$value'.trim().isNotEmpty).firstOrNull;
    final date = '${device['start_date'] ?? ''}';
    final parsed = DateTime.tryParse(date);
    final day =
        parsed?.day.toString() ??
        RegExp(r'\d{1,2}').firstMatch(date)?.group(0) ??
        '16';
    return InkWell(
      onTap: () => _open(id),
      child: Container(
        height: 130,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: id == 'weather'
              ? const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF29478E), Color(0xFF527DC7)],
                )
              : null,
          color: id == 'weather'
              ? null
              : const Color(0xFFF1F3FF).withValues(alpha: .93),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.white.withValues(alpha: .3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: id == 'clock'
              ? [
                  const Text(
                    'Jam cerita',
                    style: TextStyle(color: Color(0xFF202333), fontSize: 12),
                  ),
                  const Spacer(),
                  FittedBox(
                    child: Text(
                      clock,
                      style: const TextStyle(
                        color: Color(0xFF202333),
                        fontSize: 32,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    date,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF606576),
                      fontSize: 9,
                    ),
                  ),
                ]
              : id == 'weather'
              ? [
                  Text(
                    '${weather['city'] ?? device['city'] ?? 'Kota cerita'}',
                    maxLines: 1,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          temperature == null ? 'Cuaca' : '$temperature°',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 34,
                            fontWeight: FontWeight.w300,
                          ),
                        ),
                      ),
                      const Icon(Icons.cloud, color: Colors.white, size: 25),
                    ],
                  ),
                  Text(
                    '${weather['condition'] ?? device['weather_cond'] ?? 'Berawan'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 10),
                  ),
                ]
              : [
                  Text(
                    parsed == null
                        ? date.split(',').first
                        : [
                            'Senin',
                            'Selasa',
                            'Rabu',
                            'Kamis',
                            'Jumat',
                            'Sabtu',
                            'Minggu',
                          ][parsed.weekday - 1],
                    maxLines: 1,
                    style: const TextStyle(
                      color: Color(0xFFCF3D4D),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    day,
                    style: const TextStyle(
                      color: Color(0xFF202333),
                      fontSize: 40,
                      fontWeight: FontWeight.w300,
                      height: 1,
                    ),
                  ),
                  const Text(
                    'Kalender cerita',
                    style: TextStyle(color: Color(0xFF606576), fontSize: 9),
                  ),
                ],
        ),
      ),
    );
  }

  Widget _appIcon(String id, {bool label = true}) {
    final name = id == 'chat'
        ? (const {
                'whatsapp': 'WhatsApp',
                'line': 'LINE',
                'kakao': 'KakaoTalk',
                'imessage': 'Messages',
                'messages': 'Messages',
              }['${device['chat_app'] ?? 'imessage'}'] ??
              'Messages')
        : modernAppNames[id] ?? (id == 'settings' ? 'Settings' : id);
    return Semantics(
      label: name,
      button: true,
      child: InkWell(
        onTap: () => _open(id),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppIcon(
              appKey: id == 'voice'
                  ? 'music'
                  : id == 'journal'
                  ? 'notes'
                  : id == 'chat'
                  ? '${device['chat_app'] ?? 'whatsapp'}'
                  : id == 'social'
                  ? 'x'
                  : id == 'browser'
                  ? 'safari'
                  : id,
              size: 50,
              badge: id == 'chat'
                  ? '${modernMap(device['unread']).values.fold<int>(0, (a, b) => a + (int.tryParse('$b') ?? 0))}'
                  : null,
            ),
            if (label) ...[
              const SizedBox(height: 6),
              Text(
                modernAppStatus(_phone, id) == 'locked'
                    ? '$name (terkunci)'
                    : name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  color: _wallpaperScreen ? Colors.white : foreground,
                  fontFamily: '.SF Pro Text',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _chat() {
    final chatData = modernMap(_apps[_chatVariant] ?? _apps['chat']);
    final secondary =
        _chatVariant.isNotEmpty &&
        _chatVariant != '${device['chat_app'] ?? 'whatsapp'}';
    final archive = modernMap(
      secondary && chatData['secondary_conversations'] is Map
          ? chatData['secondary_conversations']
          : chatData['conversations'],
    );
    if (_showArchive) {
      return Column(
        children: [
          _header('Chats & groups'),
          if (_archiveContact == null)
            Expanded(
              child: ListView(
                children: [
                  ListTile(
                    title: const Text('Cerita utama'),
                    leading: const Icon(Icons.play_circle_outline),
                    onTap: () => setState(() => _showArchive = false),
                  ),
                  for (final e in archive.entries)
                    ListTile(
                      leading: const Icon(Icons.chat_bubble_outline),
                      title: Text(_name(e.key)),
                      subtitle: Text('${modernList(e.value).length} pesan'),
                      onTap: () => setState(() => _archiveContact = e.key),
                    ),
                ],
              ),
            )
          else
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(14),
                children: [
                  TextButton(
                    onPressed: () => setState(() => _archiveContact = null),
                    child: const Text('Kembali ke percakapan'),
                  ),
                  for (final raw in modernList(archive[_archiveContact]).where(
                    (m) =>
                        modernMap(m)['app'] == null ||
                        modernMap(m)['app'] == _chatVariant,
                  ))
                    _bubble({...modernMap(raw), 'contact': _archiveContact}),
                ],
              ),
            ),
        ],
      );
    }
    final scene = _runtime.current;
    final kind = _runtime.type;
    return Column(
      children: [
        _header(
          _name(scene['contact']).isEmpty
              ? 'Messages'
              : _name(scene['contact']),
        ),
        if ('${device['secondary_chat_app'] ?? ''}'.isNotEmpty &&
            device['secondary_chat_app'] != 'none')
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: SegmentedButton<String>(
              segments: [
                ButtonSegment(
                  value: '${device['chat_app'] ?? 'whatsapp'}',
                  label: Text('${device['chat_app'] ?? 'WhatsApp'}'),
                ),
                ButtonSegment(
                  value: '${device['secondary_chat_app']}',
                  label: Text('${device['secondary_chat_app']}'),
                ),
              ],
              selected: {
                _chatVariant.isEmpty
                    ? '${device['chat_app'] ?? 'whatsapp'}'
                    : _chatVariant,
              },
              onSelectionChanged: (v) => setState(() => _chatVariant = v.first),
            ),
          ),
        Row(
          children: [
            TextButton(
              onPressed: () => setState(() => _showArchive = true),
              child: const Text('Chats & groups'),
            ),
            const Spacer(),
            if (widget.isTestRig)
              Text(
                '${_runtime.points} poin',
                style: const TextStyle(fontSize: 11),
              ),
            const SizedBox(width: 12),
          ],
        ),
        Expanded(
          child: ListView(
            controller: _chatScroll,
            padding: const EdgeInsets.all(14),
            children: [
              if (modernMap(scene['atmosphere'])['transition_text'] != null)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(
                    _text(modernMap(scene['atmosphere'])['transition_text']),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontStyle: FontStyle.italic),
                  ),
                ),
              for (final message in _runtime.visibleMessages) _bubble(message),
              if (_runtime.allMessagesShown &&
                  ![
                    'chat',
                    'choice',
                    'call',
                    'facetime',
                    'photo',
                  ].contains(kind) &&
                  '${scene['text'] ?? scene['content'] ?? ''}'.isNotEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(_text(scene['text'] ?? scene['content'])),
                  ),
                ),
              if (_playingMessage)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    _typingText,
                    style: const TextStyle(fontStyle: FontStyle.italic),
                  ),
                ),
              if (_runtime.allMessagesShown &&
                  _runtime.pendingTarget == null &&
                  [
                    'call',
                    'facetime',
                    'photo',
                    'send_photo',
                    'write_note',
                    'post_on_x',
                    'note_unlock',
                    'mail',
                  ].contains(kind))
                _gate(),
              if (_runtime.canChoose && _pendingReply == null)
                for (var i = 0; i < _runtime.choices.length; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: OutlinedButton(
                      key: ValueKey('choice_$i'),
                      onPressed: () => _choose(i),
                      child: Text(_text(_runtime.choices[i]['text'])),
                    ),
                  ),
            ],
          ),
        ),
        if (_guided && (_pendingReply != null || _runtime.canChoose))
          _guidedComposer(),
        if (!_runtime.canChoose &&
            (!_guided ||
                (_runtime.allMessagesShown && _runtime.pendingTarget == null)))
          Padding(
            padding: const EdgeInsets.all(12),
            child: FilledButton.icon(
              key: const Key('modern_next_message'),
              onPressed:
                  (_playingMessage ||
                      (_runtime.allMessagesShown &&
                          ['call', 'facetime', 'photo'].contains(kind) &&
                          !_runtime.gateAccepted))
                  ? null
                  : _advance,
              icon: const Icon(Icons.arrow_upward),
              label: Text(
                _runtime.pendingTarget != null
                    ? 'Baca balasan'
                    : _runtime.allMessagesShown
                    ? 'Lanjut cerita'
                    : 'Baca pesan berikutnya',
              ),
            ),
          ),
      ],
    );
  }

  Widget _bubble(Map<String, dynamic> message) {
    final app =
        '${message['app'] ?? _runtime.current['app'] ?? device['chat_app'] ?? 'imessage'}';
    final outgoing =
        const {
          'whatsapp': Color(0xFF005C4B),
          'line': Color(0xFF06C755),
          'kakao': Color(0xFFFEE500),
          'kakaotalk': Color(0xFFFEE500),
        }[app] ??
        const Color(0xFF007AFF);
    final me =
        _runtime.isOwnerSender(message['sender']) ||
        message['side'] == 'right' ||
        message['is_me'] == true;
    return Align(
      alignment: me ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 320),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: me
              ? outgoing
              : (dark ? const Color(0xFF29292D) : Colors.white),
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(me ? 18 : 5),
            bottomRight: Radius.circular(me ? 5 : 18),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (message['kind'] == 'post_on_x')
              const Text(
                'Post X · Terkirim',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            if (!me)
              Text(
                _name(
                  message['sender'] == 'them'
                      ? message['contact']
                      : message['sender'],
                ),
                style: TextStyle(
                  color: me ? Colors.white70 : Colors.grey,
                  fontSize: 11,
                ),
              ),
            if (modernList(message['drafts']).isNotEmpty)
              Text(
                modernList(
                  message['drafts'],
                ).map((v) => 'Draf dihapus: ${_text(v)}').join('\n'),
                style: const TextStyle(
                  fontSize: 11,
                  fontStyle: FontStyle.italic,
                ),
              ),
            Text(
              _text(message['text']),
              style: TextStyle(
                color: me ? Colors.white : foreground,
                fontSize: 15,
              ),
            ),
            if ('${message['media_url'] ?? ''}'.isNotEmpty)
              _image('${message['media_url']}'),
            if (message['attachments'] is List)
              _content(message['attachments']),
            if ('${message['time'] ?? ''}'.isNotEmpty)
              Text(
                '${message['time']}',
                style: const TextStyle(fontSize: 10, color: Colors.grey),
              ),
          ],
        ),
      ),
    );
  }

  Widget _gate() {
    final scene = _runtime.current;
    final kind = _runtime.type;
    if (_runtime.gateAccepted) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: Text('Tindakan selesai.', textAlign: TextAlign.center),
      );
    }
    if (kind == 'photo') {
      return _image(modernScenePhoto(scene));
    }
    if (kind == 'send_photo') {
      final gallery = <String>{};
      void addPhoto(dynamic raw) {
        final item = modernMap(raw);
        final url = modernFirstText([
          raw,
          item['url'],
          item['image_url'],
          item['src'],
        ]).trim();
        if (url.isNotEmpty) gallery.add(url);
      }

      final photos = _apps['photos'];
      for (final raw in modernList(
        photos is List ? photos : modernMap(photos)['sections'],
      ).followedBy(modernList(widget.script['photos']))) {
        final map = modernMap(raw);
        if (map['photos'] is List ||
            map['items'] is List ||
            map['images'] is List) {
          modernList(
            map['photos'] ?? map['items'] ?? map['images'],
          ).forEach(addPhoto);
        } else {
          addPhoto(raw);
        }
      }
      addPhoto(modernScenePhoto(scene));
      final candidates = gallery.toList();
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Kirim foto',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              Text(
                'Kepada ${_name(scene['contact'])}',
                style: const TextStyle(color: Colors.grey),
              ),
              if (_gateError.isNotEmpty)
                Text(_gateError, style: const TextStyle(color: Colors.red)),
              if (_pendingPhoto == null)
                OutlinedButton.icon(
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('Buka Galeri'),
                  onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    showDragHandle: true,
                    builder: (ctx) => GridView.builder(
                      padding: const EdgeInsets.all(16),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            crossAxisSpacing: 6,
                            mainAxisSpacing: 6,
                          ),
                      itemCount: candidates.length,
                      itemBuilder: (_, i) {
                        final url = candidates[i];
                        return InkWell(
                          key: ValueKey('gallery_$i'),
                          onTap: () {
                            Navigator.pop(ctx);
                            setState(() => _pendingPhoto = url);
                          },
                          child: _image(url),
                        );
                      },
                    ),
                  ),
                )
              else ...[
                const SizedBox(height: 12),
                SizedBox(height: 160, child: _image(_pendingPhoto!)),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    TextButton(
                      onPressed: () => setState(() => _pendingPhoto = null),
                      child: const Text('Pilih foto lain'),
                    ),
                    FilledButton(
                      onPressed: () {
                        if (_acceptAction(_pendingPhoto!)) {
                          setState(() => _pendingPhoto = null);
                        }
                      },
                      child: const Text('Kirim foto'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      );
    }
    if (['write_note', 'post_on_x'].contains(kind)) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              Text(
                kind == 'write_note' ? 'Tulis catatan' : 'Tulis post X',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: ValueKey('action_${_runtime.sceneId}'),
                initialValue: _actionText,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Teks yang akan disimpan',
                  border: OutlineInputBorder(),
                ),
                onChanged: (v) => setState(() => _actionText = v),
              ),
              FilledButton(
                onPressed: _actionText.trim().isEmpty
                    ? null
                    : () => _acceptAction(_actionText),
                child: Text(
                  kind == 'write_note'
                      ? 'Simpan catatan'
                      : 'Kirim post dalam cerita',
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (kind == 'note_unlock') {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              const Text(
                'Buka catatan',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              TextFormField(
                key: ValueKey('unlock_${_runtime.sceneId}'),
                decoration: InputDecoration(
                  labelText: 'Kata pembuka catatan',
                  errorText: _gateError.isEmpty ? null : _gateError,
                ),
                onChanged: (v) => _noteCode = v,
              ),
              FilledButton(
                onPressed: () => _acceptAction(_noteCode),
                child: const Text('Buka catatan'),
              ),
            ],
          ),
        ),
      );
    }
    if (kind == 'mail') {
      final mail = _sceneMail();
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${mail['subject'] ?? scene['title'] ?? 'Email'}',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                'Dari ${mail['from'] ?? ''} • Kepada ${mail['to'] ?? ''}',
                style: const TextStyle(color: Colors.grey, fontSize: 11),
              ),
              const SizedBox(height: 12),
              if (mail['direction'] == 'send') ...[
                TextFormField(
                  key: ValueKey('mail_${_runtime.sceneId}'),
                  initialValue: _actionText,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Isi email cerita',
                  ),
                  onChanged: (v) => setState(() => _actionText = v),
                ),
                FilledButton(
                  onPressed: _actionText.trim().isEmpty
                      ? null
                      : () => _acceptAction(_actionText),
                  child: const Text('Kirim dalam cerita'),
                ),
              ] else ...[
                Text(_text(mail['body'] ?? scene['text'])),
                FilledButton(
                  onPressed: () => _acceptAction('read'),
                  child: const Text('Selesai membaca'),
                ),
              ],
            ],
          ),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: dark
              ? [const Color(0xFF263244), const Color(0xFF111827)]
              : [const Color(0xFFDDE8F5), const Color(0xFFB8CBDF)],
        ),
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        children: [
          _avatar(
            cast
                .where((c) => c['id'] == scene['contact'])
                .firstOrNull?['avatar'],
            _name(scene['contact']),
            size: 76,
          ),
          const SizedBox(height: 16),
          Text(
            _name(scene['contact'] ?? scene['caller']),
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w600),
          ),
          Text(
            _callConnected
                ? 'Panggilan tersambung'
                : kind == 'facetime'
                ? 'FaceTime masuk'
                : 'Panggilan Masuk...',
          ),
          const SizedBox(height: 20),
          if (_callConnected) ...[
            if (kind == 'facetime' && '${scene['image_url'] ?? ''}'.isNotEmpty)
              _image('${scene['image_url']}'),
            if ('${scene['audio_url'] ?? ''}'.isNotEmpty)
              _audioControl('${scene['audio_url']}'),
            if ('${scene['video_url'] ?? ''}'.isNotEmpty)
              _audioControl('${scene['video_url']}', video: true),
            Text(
              _text(
                modernFirstText([
                  scene['transcript'],
                  scene['dialogue'],
                  scene['text'],
                  scene['content'],
                ]),
              ),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () => _acceptAction('accepted'),
              child: const Text('Akhiri panggilan'),
            ),
          ] else
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                FilledButton.tonal(
                  onPressed: () {
                    setState(() {
                      _runtime.history.add({
                        'id': '${_runtime.sceneId}:declined',
                        'scene_id': _runtime.sceneId,
                        'sender': 'them',
                        'text': scene['declined_text'] ?? 'Panggilan ditolak.',
                      });
                    });
                    _acceptAction('declined');
                  },
                  child: const Text('Tolak'),
                ),
                FilledButton(
                  onPressed: () => setState(() => _callConnected = true),
                  child: const Text('Angkat'),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _application(String app) {
    final value = _apps[app];
    final scene = _runtime.current;
    final active =
        [
          'write_note',
          'post_on_x',
          'open_instagram',
          'mail',
          'bank',
          'youtube',
          'shopee',
        ].contains(_runtime.type) &&
        _applied.contains(_runtime.sceneId);
    return Column(
      children: [
        _header(modernAppNames[app] ?? app),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (value == null)
                const Center(child: Text('Belum ada isi aplikasi.'))
              else if (app == 'calendar')
                _calendar(value)
              else if (app == 'mail')
                _mail(value)
              else if (app == 'browser')
                _browser(value)
              else if (app == 'weather')
                _weather(value)
              else if (app == 'music')
                _music(value)
              else if (app == 'chat')
                _archiveChats(value)
              else if (app == 'instagram')
                _instagram(value)
              else if (app == 'social')
                _social(value)
              else if (app == 'photos')
                _photos(value)
              else if (app == 'notes')
                _notes(value)
              else if (app == 'phone' || app == 'facetime')
                _phoneCalls(value)
              else
                _content(value),
            ],
          ),
        ),
        if (active)
          Padding(
            padding: const EdgeInsets.all(12),
            child: FilledButton(
              onPressed: () {
                setState(() {
                  _runtime.advance();
                  _screen = 'chat';
                  _applyScene();
                });
                _save();
              },
              child: Text('Lanjut: ${scene['title'] ?? 'cerita'}'),
            ),
          ),
      ],
    );
  }

  Widget _notes(dynamic value) {
    final notes = modernList(value).map(modernMap).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Catatan',
          style: TextStyle(fontSize: 30, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 14),
        for (final note in notes)
          Container(
            decoration: BoxDecoration(
              color: dark ? const Color(0xFF232326) : const Color(0xFFFFFBEF),
              borderRadius: BorderRadius.circular(14),
            ),
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: note['locked'] == true
                  ? const Icon(Icons.lock_outline, color: Colors.amber)
                  : null,
              title: Text(
                '${note['title'] ?? 'Catatan'}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                note['locked'] == true
                    ? 'Catatan terkunci'
                    : _text(note['body'] ?? note['text']),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              onTap: note['locked'] == true
                  ? null
                  : () => _detailSheet(
                      'Notes',
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            '${note['title'] ?? ''}',
                            style: const TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 20),
                          SelectableText(
                            _text(note['body'] ?? note['text']),
                            style: const TextStyle(fontSize: 17, height: 1.65),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        if (notes.isEmpty) const Text('Belum ada catatan.'),
      ],
    );
  }

  Widget _photos(dynamic value) {
    final sections = value is List
        ? modernList(value)
        : modernList(modernMap(value)['sections']);
    final photos = <dynamic>[];
    for (final raw in sections) {
      final section = modernMap(raw);
      final items = section['photos'] ?? section['items'];
      if (items is List) {
        photos.addAll(items);
      } else {
        photos.add(raw);
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Perpustakaan',
          style: TextStyle(fontSize: 30, fontWeight: FontWeight.bold),
        ),
        Text(
          '${photos.length} foto',
          style: const TextStyle(color: Colors.grey),
        ),
        const SizedBox(height: 16),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 3,
            mainAxisSpacing: 3,
          ),
          itemCount: photos.length,
          itemBuilder: (context, index) {
            final raw = photos[index];
            final item = modernMap(raw);
            final url = raw is String
                ? raw
                : '${item['url'] ?? item['image_url'] ?? ''}';
            return InkWell(
              onTap: () => _detailSheet(
                'Foto',
                Column(
                  children: [
                    _image(url),
                    const SizedBox(height: 12),
                    Text(_text(item['caption'])),
                  ],
                ),
              ),
              child: Image.network(
                url,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  color: Colors.grey.withValues(alpha: .15),
                  child: const Icon(Icons.broken_image_outlined),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _instagram(dynamic value) {
    final profile = modernMap(value);
    final posts = modernList(profile['posts']).map(modernMap).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _avatar(profile['avatar'], profile['name'] ?? profile['username']),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${profile['username'] ?? owner}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 19,
                    ),
                  ),
                  Text(
                    '${posts.length} postingan  •  ${profile['followers'] ?? 0} pengikut',
                    style: const TextStyle(fontSize: 11),
                  ),
                  Text(
                    _text(profile['bio']),
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        if (modernList(profile['stories']).isNotEmpty)
          SizedBox(
            height: 84,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final raw in modernList(profile['stories']))
                  InkWell(
                    onTap: () => _detailSheet('Story', _content(raw)),
                    child: Padding(
                      padding: const EdgeInsets.only(right: 14),
                      child: Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: const Color(0xFFE1306C),
                                width: 2,
                              ),
                            ),
                            child: _avatar(
                              modernMap(raw)['image_url'] ??
                                  modernMap(raw)['avatar'],
                              modernMap(raw)['handle'] ?? profile['username'],
                              size: 42,
                            ),
                          ),
                          Text(
                            '${modernMap(raw)['handle'] ?? profile['username'] ?? ''}',
                            style: const TextStyle(fontSize: 10),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        for (final post in posts)
          Padding(
            padding: const EdgeInsets.only(bottom: 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    _avatar(
                      post['avatar'] ?? profile['avatar'],
                      post['handle'] ?? profile['username'],
                      size: 30,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${post['handle'] ?? profile['username'] ?? owner}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    const Icon(Icons.more_horiz),
                  ],
                ),
                const SizedBox(height: 10),
                if ('${post['image_url'] ?? post['image'] ?? ''}'.isNotEmpty)
                  _image('${post['image_url'] ?? post['image']}'),
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Sukai postingan',
                      onPressed: () {
                        setState(() => post['_liked'] = post['_liked'] != true);
                        _save();
                      },
                      icon: Icon(
                        post['_liked'] == true
                            ? Icons.favorite
                            : Icons.favorite_border,
                        color: post['_liked'] == true ? Colors.red : null,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Komentar',
                      onPressed: () => _detailSheet(
                        'Komentar',
                        _content(post['comments'] ?? []),
                      ),
                      icon: const Icon(Icons.chat_bubble_outline),
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: 'Simpan postingan',
                      onPressed: () => setState(
                        () => post['_saved'] = post['_saved'] != true,
                      ),
                      icon: Icon(
                        post['_saved'] == true
                            ? Icons.bookmark
                            : Icons.bookmark_border,
                      ),
                    ),
                  ],
                ),
                Text(
                  '${(int.tryParse('${post['likes'] ?? 0}') ?? 0) + (post['_liked'] == true ? 1 : 0)} suka',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
                Text(
                  _text(post['caption'] ?? post['text']),
                  style: const TextStyle(height: 1.4),
                ),
              ],
            ),
          ),
        if (modernList(profile['reels']).isNotEmpty) ...[
          const Text(
            'Reels',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          for (final reel in modernList(profile['reels'])) _content(reel),
        ],
      ],
    );
  }

  Widget _social(dynamic value) {
    final social = modernMap(value);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Untuk Anda',
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
        ),
        const Divider(height: 24),
        for (final raw in modernList(social['posts']))
          Builder(
            builder: (context) {
              final post = modernMap(raw);
              return Container(
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: foreground.withValues(alpha: .12),
                    ),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _avatar(
                      post['avatar'],
                      post['name'] ?? post['handle'],
                      size: 40,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${post['name'] ?? owner}  @${post['handle'] ?? social['self'] ?? ''}',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _text(post['text'] ?? post['caption']),
                            style: const TextStyle(fontSize: 15, height: 1.4),
                          ),
                          if ('${post['image_url'] ?? ''}'.isNotEmpty)
                            _image('${post['image_url']}'),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              IconButton(
                                tooltip: 'Balasan',
                                onPressed: () => _detailSheet(
                                  'Balasan',
                                  _content(
                                    post['comments'] ?? post['replies'] ?? [],
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.chat_bubble_outline,
                                  size: 17,
                                ),
                              ),
                              const Icon(Icons.repeat, size: 17),
                              IconButton(
                                tooltip: 'Sukai cuitan',
                                onPressed: () => setState(
                                  () => post['_liked'] = post['_liked'] != true,
                                ),
                                icon: Icon(
                                  post['_liked'] == true
                                      ? Icons.favorite
                                      : Icons.favorite_border,
                                  size: 17,
                                  color: post['_liked'] == true
                                      ? Colors.pink
                                      : null,
                                ),
                              ),
                              const Icon(Icons.bar_chart, size: 17),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _avatar(dynamic url, dynamic label, {double size = 54}) =>
      CircleAvatar(
        radius: size / 2,
        backgroundColor: const Color(0xFF64748B),
        backgroundImage: url is String && url.isNotEmpty
            ? NetworkImage(url)
            : null,
        child: url is String && url.isNotEmpty
            ? null
            : Text(
                '${label ?? '?'}'.isEmpty
                    ? '?'
                    : '${label ?? '?'}'[0].toUpperCase(),
                style: TextStyle(color: Colors.white, fontSize: size * .32),
              ),
      );
  Widget _phoneCalls(dynamic value) {
    final phone = modernMap(value);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Terbaru',
          style: TextStyle(fontSize: 30, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 14),
        for (final raw in modernList(phone['calls']))
          Builder(
            builder: (context) {
              final call = modernMap(raw);
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  call['direction'] == 'outgoing'
                      ? Icons.call_made
                      : Icons.call_received,
                  color: call['status'] == 'missed' ? Colors.red : Colors.grey,
                ),
                title: Text(
                  _name(call['contact'] ?? call['name']),
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: call['status'] == 'missed' ? Colors.red : foreground,
                  ),
                ),
                subtitle: Text(
                  modernFirstText([
                    call['status'],
                    call['transcript'],
                    call['duration'],
                  ]),
                ),
                trailing: Text(
                  '${call['time'] ?? ''}',
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                ),
                onTap: () => _detailSheet('Panggilan', _content(call)),
              );
            },
          ),
      ],
    );
  }

  Widget _archiveChats(dynamic value) {
    final chat = modernMap(value);
    final conversations = modernMap(chat['conversations']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final entry in conversations.entries)
          ExpansionTile(
            title: Text(_name(entry.key)),
            subtitle: Text('${modernList(entry.value).length} pesan'),
            children: [
              for (final raw in modernList(entry.value))
                _bubble({...modernMap(raw), 'contact': entry.key}),
            ],
          ),
      ],
    );
  }

  Widget _mail(dynamic value) {
    final list =
        (value is List
                ? modernList(value)
                : modernList(modernMap(value)['messages']))
            .map(modernMap)
            .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Kotak masuk',
          style: Theme.of(
            context,
          ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 14),
        for (final mail in list)
          Container(
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: foreground.withValues(alpha: .12)),
              ),
            ),
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: mail['unread'] == true
                      ? const Color(0xFF007AFF)
                      : Colors.transparent,
                ),
              ),
              title: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${mail['from'] ?? mail['to'] ?? 'Mail'}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  Text(
                    '${mail['date'] ?? ''}',
                    style: const TextStyle(fontSize: 10, color: Colors.grey),
                  ),
                ],
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${mail['subject'] ?? mail['title'] ?? '(Tanpa subjek)'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: foreground,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    _text(mail['body']),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
              onTap: () => _detailSheet(
                'Email',
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${mail['subject'] ?? ''}',
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text('Dari: ${mail['from'] ?? ''}'),
                    Text('Kepada: ${mail['to'] ?? ''}'),
                    Text(
                      '${mail['date'] ?? ''}',
                      style: const TextStyle(color: Colors.grey),
                    ),
                    const Divider(height: 30),
                    SelectableText(
                      _text(mail['body']),
                      style: const TextStyle(fontSize: 16, height: 1.5),
                    ),
                    if (mail['attachments'] is List)
                      _content(mail['attachments']),
                  ],
                ),
              ),
            ),
          ),
        if (list.isEmpty)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Text('Tidak ada email.'),
          ),
      ],
    );
  }

  void _detailSheet(String title, Widget content) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(ctx).height * .78,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Tutup',
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(22),
                  child: content,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _browser(dynamic value) {
    final data = modernMap(value);
    final articles = modernList(data['articles']).map(modernMap).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: foreground.withValues(alpha: .06),
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Row(
            children: [
              Icon(Icons.lock_outline, size: 14),
              SizedBox(width: 8),
              Expanded(child: Text('Safari', textAlign: TextAlign.center)),
              Icon(Icons.refresh, size: 18),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const Text(
          'Daftar bacaan',
          style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        for (final article in articles)
          Card(
            child: ListTile(
              leading: const Icon(
                Icons.article_outlined,
                color: Color(0xFF007AFF),
              ),
              title: Text(
                '${article['title'] ?? ''}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                '${article['summary'] ?? article['source'] ?? ''}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _detailSheet(
                'Safari',
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${article['category'] ?? article['type'] ?? ''}'
                          .toUpperCase(),
                      style: const TextStyle(
                        color: Colors.blue,
                        fontSize: 10,
                        letterSpacing: 1.4,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '${article['title'] ?? ''}',
                      style: const TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.bold,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '${article['source'] ?? ''}  ${article['date'] ?? ''}',
                      style: const TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                    const Divider(height: 32),
                    if ('${article['summary'] ?? ''}'.isNotEmpty)
                      Text(
                        _text(article['summary']),
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          height: 1.5,
                        ),
                      ),
                    const SizedBox(height: 14),
                    SelectableText(
                      _text(article['body']),
                      style: const TextStyle(fontSize: 16, height: 1.7),
                    ),
                    if ('${article['note'] ?? ''}'.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 18),
                        child: Text(
                          _text(article['note']),
                          style: const TextStyle(fontStyle: FontStyle.italic),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        const SizedBox(height: 24),
        const Text(
          'Pencarian terakhir',
          style: TextStyle(fontSize: 19, fontWeight: FontWeight.w600),
        ),
        for (final search in modernList(data['searches']))
          ListTile(
            leading: const Icon(Icons.history, size: 18),
            title: Text(_text(search)),
          ),
      ],
    );
  }

  Widget _weather(dynamic value) {
    final weather = modernMap(value);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Colors.indigo.shade700, Colors.blue.shade300],
            ),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${weather['city'] ?? device['city'] ?? ''}',
                style: const TextStyle(color: Colors.white, fontSize: 22),
              ),
              Text(
                '${weather['temperature'] ?? device['weather_temp'] ?? ''}°',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 60,
                  fontWeight: FontWeight.w200,
                ),
              ),
              Text(
                '${weather['condition'] ?? device['weather_cond'] ?? ''}',
                style: const TextStyle(color: Colors.white),
              ),
              Text(
                '${weather['summary'] ?? ''}',
                style: const TextStyle(color: Colors.white70),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text('Per jam', style: Theme.of(context).textTheme.titleMedium),
        SizedBox(
          height: 100,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final h in modernList(weather['hourly']))
                Padding(
                  padding: const EdgeInsets.all(6),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        children: [
                          Text('${modernMap(h)['time'] ?? ''}'),
                          Text('${modernMap(h)['temperature'] ?? ''}°'),
                          Text('${modernMap(h)['condition'] ?? ''}'),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text('Per hari', style: Theme.of(context).textTheme.titleMedium),
        for (final raw in modernList(weather['daily']))
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              '${modernMap(raw)['date'] ?? modernMap(raw)['day'] ?? modernMap(raw)['time'] ?? ''}',
            ),
            subtitle: Text('${modernMap(raw)['condition'] ?? ''}'),
            trailing: Text(
              '${modernMap(raw)['low'] ?? modernMap(raw)['temperature'] ?? ''}°  /  ${modernMap(raw)['high'] ?? modernMap(raw)['temperature'] ?? ''}°',
            ),
          ),
        const SizedBox(height: 16),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 1.7,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          children: [
            for (final metric in {
              'feels_like': 'Terasa seperti',
              'humidity': 'Kelembapan',
              'wind': 'Angin',
              'uv': 'Indeks UV',
              'sunrise': 'Matahari terbit',
              'sunset': 'Matahari terbenam',
              'precipitation': 'Curah hujan',
            }.entries)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.blue.withValues(alpha: .10),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      metric.value,
                      style: const TextStyle(fontSize: 10, color: Colors.grey),
                    ),
                    const Spacer(),
                    Text(
                      '${weather[metric.key] ?? '-'}',
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _music(dynamic value) {
    final music = modernMap(value);
    final tracks = modernList(music['tracks']).map(modernMap).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            width: 180,
            height: 180,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFFE375F), Color(0xFFB01842)],
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Icon(Icons.music_note, size: 100, color: Colors.white),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          '${music['title'] ?? 'Playlist'}',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 6),
        Text(
          '${music['note'] ?? ''}',
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.grey),
        ),
        const SizedBox(height: 22),
        for (var i = 0; i < tracks.length; i++)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading:
                tracks[i]['image_url'] is String &&
                    '${tracks[i]['image_url']}'.isNotEmpty
                ? SizedBox(
                    width: 42,
                    height: 42,
                    child: _image('${tracks[i]['image_url']}'),
                  )
                : SizedBox(
                    width: 42,
                    child: Text(
                      '${i + 1}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.grey),
                    ),
                  ),
            title: Text('${tracks[i]['title'] ?? ''}'),
            subtitle: Text('${tracks[i]['artist'] ?? ''}'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${tracks[i]['duration'] ?? ''}',
                  style: const TextStyle(fontSize: 10, color: Colors.grey),
                ),
                IconButton(
                  tooltip: 'Putar ${tracks[i]['title'] ?? 'lagu'}',
                  icon: Icon(
                    _audio.playing
                        ? Icons.pause_circle_outline
                        : Icons.play_circle_outline,
                    color: const Color(0xFFFA2D55),
                  ),
                  onPressed: () =>
                      _playTrack('${tracks[i]['audio_url'] ?? ''}'),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Future<void> _playTrack(String url) async {
    if (url.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Audio belum disertakan penulis.')),
      );
      return;
    }
    try {
      if (_audio.playing) {
        await _audio.pause();
      } else {
        await _audio.setUrl(url);
        unawaited(_audio.play());
      }
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Audio tidak dapat diputar.')),
        );
      }
    }
  }

  Widget _calendar(dynamic raw) {
    final calendar = modernMap(raw);
    final date = DateTime.tryParse('${device['start_date'] ?? ''}');
    final year = (calendar['year'] as num?)?.toInt() ?? date?.year ?? 2026;
    final month = ((calendar['month'] as num?)?.toInt() ?? date?.month ?? 1)
        .clamp(1, 12);
    final first = DateTime(year, month);
    final days = DateTime(year, month + 1, 0).day;
    final offset = first.weekday - 1;
    final events = modernList(calendar['events']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '$month / $year',
          style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            for (final label in [
              'Sen',
              'Sel',
              'Rab',
              'Kam',
              'Jum',
              'Sab',
              'Min',
            ])
              Expanded(child: Text(label, textAlign: TextAlign.center)),
          ],
        ),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            for (var i = 0; i < offset + days; i++)
              if (i < offset)
                const SizedBox()
              else
                Builder(
                  builder: (context) {
                    final day = i - offset + 1;
                    final matching = events.where((event) {
                      final parsed = DateTime.tryParse(
                        '${modernMap(event)['date'] ?? ''}',
                      );
                      return parsed?.year == year &&
                          parsed?.month == month &&
                          parsed?.day == day;
                    }).toList();
                    return InkWell(
                      onTap: matching.isEmpty
                          ? null
                          : () => showModalBottomSheet<void>(
                              context: context,
                              showDragHandle: true,
                              builder: (_) => SingleChildScrollView(
                                padding: const EdgeInsets.all(20),
                                child: _content(matching),
                              ),
                            ),
                      child: Column(
                        children: [
                          Text(
                            '$day',
                            style: TextStyle(
                              fontWeight: matching.isNotEmpty
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                          ),
                          if (matching.isNotEmpty)
                            const Icon(
                              Icons.circle,
                              size: 5,
                              color: Colors.red,
                            ),
                        ],
                      ),
                    );
                  },
                ),
          ],
        ),
        const SizedBox(height: 16),
        const Divider(height: 30),
        for (final raw in events)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Container(
              width: 4,
              height: 44,
              color: const Color(0xFFFF3B30),
            ),
            title: Text(
              '${modernMap(raw)['title'] ?? ''}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              '${modernMap(raw)['date'] ?? ''} • ${modernMap(raw)['all_day'] == true ? 'Sepanjang hari' : modernMap(raw)['time'] ?? ''}',
            ),
            onTap: () => _detailSheet(
              'Agenda',
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${modernMap(raw)['title'] ?? ''}',
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    '${modernMap(raw)['date'] ?? ''} • ${modernMap(raw)['all_day'] == true ? 'Sepanjang hari' : modernMap(raw)['time'] ?? ''}',
                  ),
                  const SizedBox(height: 18),
                  Text(
                    _text(
                      modernMap(raw)['description'] ?? modernMap(raw)['body'],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _content(dynamic value, {String keyName = ''}) {
    if (value is List) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < value.length; i++)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: _content(value[i], keyName: keyName),
              ),
            ),
        ],
      );
    }
    if (value is Map) {
      final map = modernMap(value);
      if (map['locked'] == true) {
        return const ListTile(
          leading: Icon(Icons.lock_outline),
          title: Text('Catatan terkunci'),
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final entry in map.entries)
            if (!['id', 'format_version', 'locked'].contains(entry.key) &&
                entry.value != null &&
                entry.value != '')
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: entry.value is Map || entry.value is List
                    ? ExpansionTile(
                        initiallyExpanded: true,
                        tilePadding: EdgeInsets.zero,
                        title: Text(
                          _label(entry.key),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        children: [_content(entry.value, keyName: entry.key)],
                      )
                    : _content(entry.value, keyName: entry.key),
              ),
        ],
      );
    }
    if ([
          'url',
          'image_url',
          'avatar',
          'photo',
          'media_url',
        ].contains(keyName) &&
        _isImage('$value')) {
      return _image('$value');
    }
    if ([
      'audio_url',
      'video_url',
      'video_asset',
      'playlist_url',
    ].contains(keyName)) {
      return _audioControl('$value', video: keyName.startsWith('video'));
    }
    return Text(
      _text(value),
      style: TextStyle(
        fontSize: ['title', 'name', 'subject'].contains(keyName) ? 20 : 14,
        fontWeight: ['title', 'name', 'subject'].contains(keyName)
            ? FontWeight.w700
            : FontWeight.normal,
      ),
    );
  }

  String _label(String raw) =>
      const {
        'conversations': 'Percakapan',
        'posts': 'Postingan',
        'stories': 'Stories',
        'reels': 'Reels',
        'messages': 'Pesan',
        'sections': 'Album',
        'tracks': 'Lagu',
        'events': 'Agenda',
        'transactions': 'Transaksi',
        'hourly': 'Per jam',
        'daily': 'Per hari',
        'articles': 'Artikel',
        'searches': 'Riwayat pencarian',
      }[raw] ??
      raw.replaceAll('_', ' ');
  bool _isImage(String url) =>
      url.startsWith('http') || url.startsWith('data:image/');
  Widget _image(String url) => url.isEmpty
      ? const Text('Gambar belum tersedia')
      : ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Image.network(
            url,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const Padding(
              padding: EdgeInsets.all(18),
              child: Text('Gambar tidak dapat dimuat.'),
            ),
          ),
        );
  Widget _audioControl(String url, {bool video = false}) => TextButton.icon(
    onPressed: () async {
      try {
        if (video) {
          await safeLaunchHttpsUrl(url, mode: LaunchMode.inAppBrowserView);
        } else {
          if (_audio.playing) {
            await _audio.pause();
          } else {
            await _audio.setUrl(url);
            unawaited(_audio.play());
          }
          if (mounted) setState(() {});
        }
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Media tidak dapat diputar.')),
          );
        }
      }
    },
    icon: Icon(
      video
          ? Icons.play_circle_outline
          : _audio.playing
          ? Icons.pause
          : Icons.play_arrow,
    ),
    label: Text(video ? 'Putar video' : 'Putar / jeda audio'),
  );
  Widget _ending() {
    final ending = _runtime.ending ?? _runtime.current;
    final presentation =
        '${ending['presentation'] ?? _runtime.flow['ending_presentation'] ?? 'message'}';
    final target = '${ending['target'] ?? ''}';
    dynamic targetContent;
    if (presentation == 'note' || presentation == 'notes') {
      targetContent = modernList(
        _apps['notes'],
      ).where((n) => modernMap(n)['id'] == target).firstOrNull;
    }
    if (presentation == 'instagram') {
      targetContent = modernList(
        modernMap(_apps['instagram'])['posts'],
      ).where((p) => modernMap(p)['id'] == target).firstOrNull;
    }
    return Column(
      children: [
        _header('Ending'),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(
                _text(ending['title'] ?? 'Episode selesai'),
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              Text(_text(ending['summary'] ?? ending['text'])),
              if (targetContent != null) _content(targetContent),
              for (final line in modernList(ending['lines']))
                if (line is List && line.length >= 2)
                  _bubble({
                    'sender': line[0],
                    'text': line[1],
                    'contact': target,
                  })
                else
                  _bubble(modernMap(line)),
              const SizedBox(height: 24),
              OutlinedButton(
                onPressed: _restart,
                child: const Text('Mulai ulang cerita'),
              ),
              if (widget.onBack != null)
                FilledButton(
                  onPressed: widget.onBack,
                  child: const Text('Kembali ke serial'),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _settings() => Column(
    children: [
      _header('Settings'),
      ListTile(title: Text(owner), subtitle: Text('${device['name'] ?? ''}')),
      if (device['allow_reader_name'] == true)
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextFormField(
            initialValue: _readerName,
            decoration: const InputDecoration(labelText: 'Nama karakter kamu'),
            onChanged: (v) {
              setState(() => _readerName = v);
              _save();
            },
          ),
        ),
      SwitchListTile(
        title: const Text('Tampilan gelap'),
        value: dark,
        onChanged: (v) => setState(
          () => _phone['device'] = {
            ...device,
            'appearance': v ? 'dark' : 'light',
          },
        ),
      ),
      ListTile(
        title: const Text('Mulai ulang cerita'),
        leading: const Icon(Icons.restart_alt),
        onTap: _restart,
      ),
    ],
  );
}

class _ModernWallpaperPainter extends CustomPainter {
  const _ModernWallpaperPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final full = Offset.zero & size;
    canvas.drawRect(
      full,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF101C44), Color(0xFF384CAC), Color(0xFF172044)],
        ).createShader(full),
    );
    final violet = Path()
      ..moveTo(size.width * .72, -size.height * .08)
      ..cubicTo(
        size.width * .12,
        size.height * .03,
        -size.width * .25,
        size.height * .38,
        size.width * .16,
        size.height * .65,
      )
      ..cubicTo(
        size.width * .45,
        size.height * .88,
        size.width * .93,
        size.height * .58,
        size.width * 1.09,
        size.height * .33,
      )
      ..lineTo(size.width * 1.1, -size.height * .1)
      ..close();
    canvas.drawPath(
      violet,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF908DD2), Color(0xFF6054BA), Color(0xFF3A3F91)],
        ).createShader(full),
    );
    final blue = Path()
      ..moveTo(size.width * 1.1, size.height * .31)
      ..cubicTo(
        size.width * .48,
        size.height * .43,
        size.width * .79,
        size.height * .67,
        size.width * .28,
        size.height * .79,
      )
      ..cubicTo(
        size.width * .04,
        size.height * .88,
        -size.width * .06,
        size.height * .96,
        -size.width * .13,
        size.height * 1.1,
      )
      ..lineTo(size.width * 1.1, size.height * 1.1)
      ..close();
    canvas.drawPath(
      blue,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF6AA6E4), Color(0xFF34588D), Color(0xFF192341)],
        ).createShader(full),
    );
  }

  @override
  bool shouldRepaint(covariant _ModernWallpaperPainter oldDelegate) => false;
}
