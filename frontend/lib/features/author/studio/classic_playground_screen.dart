import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/routing/classic_playground_route.dart';
import '../../../core/services/auth_provider.dart';
import '../screens/classic_studio_screen.dart';
import 'classic_local_draft.dart';
import 'classic_playground_import_dialog.dart';
import 'classic_panel_tokens.dart';
import 'classic_studio_theme.dart';

/// Offline/unauthenticated AU Classic playground ("Coba Tanpa Login").
/// Persists edits to SharedPreferences so authors can test slides before signing in.
class ClassicPlaygroundScreen extends StatefulWidget {
  const ClassicPlaygroundScreen({super.key});

  @override
  State<ClassicPlaygroundScreen> createState() =>
      _ClassicPlaygroundScreenState();
}

class _ClassicPlaygroundScreenState extends State<ClassicPlaygroundScreen> {
  final ClassicLocalDraftStore _store = ClassicLocalDraftStore();
  final TextEditingController _titleController = TextEditingController(
    text: 'AU Malam Hujan di Perpus',
  );
  final TextEditingController _contactController = TextEditingController(
    text: 'Haechan',
  );
  final TextEditingController _msgController = TextEditingController();

  String _skin = 'imessage_glass';
  bool _darkTheme = false;
  String _aspectRatio = '4:5';
  bool _nextIsMe = true;
  bool _loading = true;
  bool _syncing = false;
  ClassicPlaygroundTarget? _target;
  Future<void> _pendingWrite = Future.value();
  final List<Map<String, dynamic>> _messages = [
    {
      'sender': 'Haechan',
      'text': 'Kamu beneran nunggu di perpus sampai jam segini?',
      'time': '21:14',
      'isMe': false,
    },
    {
      'sender': 'Kamu',
      'text': 'Soalnya kamu bilang mau jelasin semuanya malam ini.',
      'time': '21:15',
      'isMe': true,
    },
  ];

  @override
  void initState() {
    super.initState();
    _loadSaved();
  }

  Future<void> _loadSaved() async {
    final saved = await _store.load();
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (saved == null) return;
      _target = saved.cloudTarget;
      _titleController.text = saved.title;
      _aspectRatio = saved.aspectRatio;
      if (saved.characters.isNotEmpty) {
        _contactController.text =
            saved.characters.first['display_name']?.toString() ?? 'Haechan';
      }
      if (saved.panels.isNotEmpty) {
        final first = saved.panels.first;
        _skin = first['skin']?.toString() ?? 'imessage_glass';
        _darkTheme = first['theme'] == 'dark';
        final rawMsgs = (first['doc_json'] as Map?)?['messages'];
        if (rawMsgs is List) {
          _messages
            ..clear()
            ..addAll(rawMsgs.whereType<Map<String, dynamic>>());
        }
      }
    });
  }

  ClassicLocalDraft _snapshot() {
    final name = _contactController.text.trim().isEmpty
        ? 'Tokoh'
        : _contactController.text.trim();
    return ClassicLocalDraft(
      title: _titleController.text.trim(),
      aspectRatio: _aspectRatio,
      cloudTarget: _target,
      characters: [
        {'char_key': 'c_lead', 'display_name': name, 'avatar_color': '#6366F1'},
      ],
      panels: [
        {
          'local_id': 'loc_1',
          'mode': 'chat',
          'skin': _skin,
          'theme': _darkTheme ? 'dark' : 'light',
          'aspect_ratio': _aspectRatio,
          'doc_json': {'contactId': 'c_lead', 'messages': List.of(_messages)},
        },
      ],
    );
  }

  void _persist() {
    final snapshot = _snapshot();
    _pendingWrite = _pendingWrite.then((_) => _store.save(snapshot)).catchError(
      (Object error) {
        if (mounted && !_syncing) _notice(error);
      },
    );
  }

  void _notice(Object error) => ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        error is StateError
            ? error.message
            : 'Draf belum dapat dipindahkan. Periksa koneksi lalu coba lagi.',
      ),
    ),
  );

  Future<void> _continue(AuthProvider auth) async {
    if (_loading || _syncing) return;
    setState(() => _syncing = true);
    try {
      await _pendingWrite;
      final draft = (_target?.seriesId ?? 0) > 0
          ? await _store.load() ?? _snapshot()
          : _snapshot();
      await _store.save(draft);
      if (!mounted) return;
      if (!auth.isLoggedIn) {
        context.go(classicPlaygroundReturnTo('/login'));
        return;
      }
      if (auth.role != 'author' && auth.role != 'admin') {
        context.go(classicPlaygroundReturnTo('/author-onboarding'));
        return;
      }
      final accountId = auth.user?['id']?.toString();
      if (accountId == null) {
        throw StateError(
          'Sesi akun belum siap. Masuk kembali untuk melanjutkan.',
        );
      }
      ClassicPlaygroundDestination? destination;
      if ((draft.cloudTarget?.seriesId ?? 0) <= 0) {
        destination = await showDialog<ClassicPlaygroundDestination>(
          context: context,
          builder: (_) => const ClassicPlaygroundImportDialog(),
        );
        if (destination == null || !mounted) return;
      }
      final target = await prepareClassicPlaygroundSync(
        draft: draft,
        store: _store,
        accountId: accountId,
        currentAccount: () => auth.user?['id']?.toString(),
        destination: destination?.seriesId == 0 ? null : destination,
      );
      final pending = await _store.load();
      if (!mounted) return;
      if (auth.user?['id']?.toString() != accountId) {
        throw StateError(
          'Akun berubah. Masuk ke akun yang sama untuk melanjutkan draf.',
        );
      }
      if (pending == null ||
          !pending.targetsEpisode(
            accountId,
            target.seriesId,
            target.episodeId,
          )) {
        throw StateError('Draf belum siap dibuka. Coba lanjutkan lagi.');
      }
      _target = target;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ClassicStudioScreen(
            seriesId: target.seriesId,
            episodeId: target.episodeId,
            episodeTitle: '${draft.title} - Episode 1',
            playgroundDraft: pending,
          ),
        ),
      );
      await _loadSaved();
      if (mounted && await _store.load() == null && mounted) {
        // The Studio confirmed storage. Leave instead of recreating the old draft.
        context.go('/author-home');
      }
    } catch (error) {
      final pending = await _store.load();
      if (!mounted) return;
      _target = pending?.cloudTarget;
      _notice(error);
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  void _addMessage() {
    final text = _msgController.text.trim();
    if (text.isEmpty) return;
    setState(() {
      _messages.add({
        'sender': _nextIsMe ? 'Kamu' : _contactController.text.trim(),
        'text': text,
        'time': '21:16',
        'isMe': _nextIsMe,
      });
      _msgController.clear();
    });
    _persist();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _contactController.dispose();
    _msgController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ClassicStudioTheme(child: Builder(builder: _buildPlayground));

  Widget _buildPlayground(BuildContext context) {
    final theme = Theme.of(context);
    final compact = MediaQuery.sizeOf(context).width < 400;
    final auth = context.watch<AuthProvider>();
    final palette = ClassicPanelTokens.chatPalette(_skin, dark: _darkTheme);
    final spec = ClassicPanelTokens.ratioSpec(_aspectRatio);
    final contact = _contactController.text.trim().isEmpty
        ? 'Haechan'
        : _contactController.text.trim();

    return Scaffold(
      backgroundColor: const Color(0xFF0D0F14),
      appBar: AppBar(
        backgroundColor: const Color(0xFF151822),
        foregroundColor: Colors.white,
        titleSpacing: compact ? 8 : null,
        title: Text(
          'AU Classic Playground',
          maxLines: compact ? 2 : 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          TextButton.icon(
            onPressed: _loading || _syncing
                ? null
                : () => unawaited(_continue(auth)),
            icon: const Icon(Icons.cloud_upload_outlined, size: 18),
            label: Text(
              _syncing
                  ? 'Menyiapkan...'
                  : compact
                  ? 'Lanjut'
                  : 'Lanjut ke Studio',
              semanticsLabel: _syncing ? null : 'Lanjut ke Studio',
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : AbsorbPointer(
                absorbing: _syncing || (_target?.seriesId ?? 0) > 0,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if ((_target?.seriesId ?? 0) > 0)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 12),
                        child: Text(
                          'Draf ini sudah disiapkan untuk akun. Pilih Lanjut ke Studio untuk melanjutkan perubahan.',
                          style: TextStyle(color: Colors.white70),
                        ),
                      ),
                    TextField(
                      controller: _titleController,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                        labelText: 'Judul Draft AU',
                        labelStyle: TextStyle(color: Colors.white70),
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (_) => _persist(),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _contactController,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                        labelText: 'Nama lawan bicara',
                        labelStyle: TextStyle(color: Colors.white70),
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (_) {
                        setState(() {});
                        _persist();
                      },
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: DropdownButtonFormField<String>(
                            initialValue: _skin,
                            isExpanded: true,
                            dropdownColor: theme.colorScheme.surface,
                            style: theme.textTheme.bodyMedium,
                            decoration: const InputDecoration(
                              labelText: 'Skin Chat',
                              border: OutlineInputBorder(),
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: 'imessage_glass',
                                child: Text('iMessage Glass'),
                              ),
                              DropdownMenuItem(
                                value: 'whatsapp',
                                child: Text('WhatsApp iOS'),
                              ),
                              DropdownMenuItem(
                                value: 'ig_dm',
                                child: Text('Instagram DM'),
                              ),
                              DropdownMenuItem(
                                value: 'telegram',
                                child: Text('Telegram'),
                              ),
                              DropdownMenuItem(
                                value: 'line',
                                child: Text('LINE'),
                              ),
                            ],
                            onChanged: (val) {
                              if (val == null) return;
                              setState(() => _skin = val);
                              _persist();
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: _aspectRatio,
                            isExpanded: true,
                            dropdownColor: theme.colorScheme.surface,
                            style: theme.textTheme.bodyMedium,
                            decoration: const InputDecoration(
                              labelText: 'Rasio',
                              border: OutlineInputBorder(),
                            ),
                            items: ClassicPanelTokens.aspectRatios.values
                                .map(
                                  (r) => DropdownMenuItem(
                                    value: r.ratio,
                                    child: Text(r.ratio),
                                  ),
                                )
                                .toList(),
                            onChanged: (val) {
                              if (val == null) return;
                              setState(() => _aspectRatio = val);
                              _persist();
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Mode Gelap Slide',
                        style: TextStyle(color: Colors.white),
                      ),
                      value: _darkTheme,
                      onChanged: (v) {
                        setState(() => _darkTheme = v);
                        _persist();
                      },
                    ),
                    const SizedBox(height: 8),
                    Center(
                      child: FittedBox(
                        child: Container(
                          width: spec.logicalWidth.toDouble(),
                          height: spec.logicalHeight.toDouble(),
                          padding: const EdgeInsets.all(
                            ClassicPanelTokens.safeInset,
                          ),
                          decoration: BoxDecoration(
                            color: palette.bg,
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: palette.headerBg,
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Text(
                                  contact,
                                  style: TextStyle(
                                    color: palette.otherText,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    fontFamily: ClassicPanelTokens.fontFamily,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 14),
                              Expanded(
                                child: ListView.separated(
                                  physics: const NeverScrollableScrollPhysics(),
                                  itemCount: _messages.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(height: 8),
                                  itemBuilder: (_, idx) {
                                    final m = _messages[idx];
                                    final isMe = m['isMe'] == true;
                                    return Align(
                                      alignment: isMe
                                          ? Alignment.centerRight
                                          : Alignment.centerLeft,
                                      child: Container(
                                        constraints: const BoxConstraints(
                                          maxWidth: 360,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 10,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isMe
                                              ? palette.meBubble
                                              : palette.otherBubble,
                                          borderRadius: BorderRadius.circular(
                                            18,
                                          ),
                                        ),
                                        child: Text(
                                          m['text']?.toString() ?? '',
                                          style: TextStyle(
                                            color: isMe
                                                ? palette.meText
                                                : palette.otherText,
                                            fontSize: 15.5,
                                            fontFamily:
                                                ClassicPanelTokens.fontFamily,
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                              Text(
                                ClassicPanelTokens.defaultWatermark,
                                style: TextStyle(
                                  color: palette.subText,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: ClassicPanelTokens.fontFamily,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        ActionChip(
                          label: Text(_nextIsMe ? 'Kamu' : contact),
                          onPressed: () =>
                              setState(() => _nextIsMe = !_nextIsMe),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _msgController,
                            style: const TextStyle(color: Colors.white),
                            decoration: const InputDecoration(
                              hintText: 'Tambah dialog...',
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
                  ],
                ),
              ),
      ),
    );
  }
}
