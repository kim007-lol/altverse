import 'dart:async';

import 'package:flutter/material.dart';

import 'classic_autosplit.dart';
import 'classic_studio_logic.dart';

class ClassicFase3EditorPanel extends StatefulWidget {
  const ClassicFase3EditorPanel({
    super.key,
    required this.panelUid,
    required this.panel,
    required this.cast,
    required this.onPatchDoc,
    this.autoSplitEnabled = true,
    this.onAutoSplitNarration,
    this.pendingCursorOffset,
    this.onClearPendingCursor,
  });

  final String panelUid;
  final Map<String, dynamic> panel;
  final List<ClassicCastMember> cast;
  final void Function(Map<String, dynamic> patch) onPatchDoc;
  final bool autoSplitEnabled;
  final void Function(List<String> pages, int cursorPageIdx, int cursorOffset)?
      onAutoSplitNarration;
  final int? pendingCursorOffset;
  final VoidCallback? onClearPendingCursor;

  @override
  State<ClassicFase3EditorPanel> createState() => _ClassicFase3EditorPanelState();
}

class _ClassicFase3EditorPanelState extends State<ClassicFase3EditorPanel> {
  late final TextEditingController _sceneHeaderCtrl;
  late final TextEditingController _titleCtrl;
  late final TextEditingController _bodyCtrl;
  late final TextEditingController _bgUrlCtrl;

  late final TextEditingController _lockTimeCtrl;
  late final TextEditingController _lockDateCtrl;
  late final TextEditingController _wallpaperUrlCtrl;
  late final TextEditingController _musicTitleCtrl;
  late final TextEditingController _musicArtistCtrl;
  late final TextEditingController _notifTextCtrl;
  late final TextEditingController _notifTimeCtrl;

  late final TextEditingController _callStatusCtrl;
  late final TextEditingController _callDurationCtrl;
  late final TextEditingController _channelCtrl;
  late final TextEditingController _callCaptionCtrl;

  String _notifApp = 'imessage';
  String _notifSenderKey = 'c_lead';
  Timer? _narrationSplitTimer;

  Map<String, dynamic> get _doc =>
      (widget.panel['doc_json'] as Map?)?.cast<String, dynamic>() ?? const {};

  String get _mode => (widget.panel['mode'] ?? 'narration').toString().toLowerCase();

  @override
  void initState() {
    super.initState();
    _sceneHeaderCtrl = TextEditingController();
    _titleCtrl = TextEditingController();
    _bodyCtrl = TextEditingController();
    _bgUrlCtrl = TextEditingController();

    _lockTimeCtrl = TextEditingController();
    _lockDateCtrl = TextEditingController();
    _wallpaperUrlCtrl = TextEditingController();
    _musicTitleCtrl = TextEditingController();
    _musicArtistCtrl = TextEditingController();
    _notifTextCtrl = TextEditingController();
    _notifTimeCtrl = TextEditingController();

    _callStatusCtrl = TextEditingController();
    _callDurationCtrl = TextEditingController();
    _channelCtrl = TextEditingController();
    _callCaptionCtrl = TextEditingController();
    _syncControllers();
  }

  @override
  void didUpdateWidget(covariant ClassicFase3EditorPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.panelUid != widget.panelUid ||
        oldWidget.panel['mode'] != widget.panel['mode'] ||
        oldWidget.panel['skin'] != widget.panel['skin']) {
      _syncControllers();
    }
    final pending = widget.pendingCursorOffset;
    if (pending != null && _mode == 'narration') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final pos = pending.clamp(0, _bodyCtrl.text.length);
        _bodyCtrl.selection = TextSelection.collapsed(offset: pos);
        widget.onClearPendingCursor?.call();
      });
    }
  }

  void _syncControllers() {
    final nar = ClassicStudioLogic.extractNarrationDoc(_doc);
    _sceneHeaderCtrl.text = (nar['sceneHeader'] ?? '').toString();
    _titleCtrl.text = (nar['title'] ?? '').toString();
    _bodyCtrl.text = (nar['text'] ?? '').toString();
    _bgUrlCtrl.text = (nar['backgroundImage'] ?? '').toString();

    final lock = ClassicStudioLogic.extractLockscreenDoc(_doc);
    final mp = (lock['musicPlayer'] as Map).cast<String, dynamic>();
    _lockTimeCtrl.text = (lock['lockTime'] ?? '09:41').toString();
    _lockDateCtrl.text = (lock['lockDate'] ?? 'Sabtu, 9 November').toString();
    _wallpaperUrlCtrl.text = (lock['wallpaperUrl'] ?? '').toString();
    _musicTitleCtrl.text = (mp['title'] ?? '').toString();
    _musicArtistCtrl.text = (mp['artist'] ?? '').toString();
    _notifTimeCtrl.text = 'Baru saja';

    final call = ClassicStudioLogic.extractCallDoc(_doc);
    _callStatusCtrl.text = (call['callStatus'] ?? 'Terhubung').toString();
    _callDurationCtrl.text = (call['callDuration'] ?? '04:12').toString();
    _channelCtrl.text = (call['channelName'] ?? '#voice-lounge').toString();
    _callCaptionCtrl.text = (call['caption'] ?? '').toString();

    if (widget.cast.isNotEmpty &&
        !widget.cast.any((c) => c.charKey == _notifSenderKey)) {
      _notifSenderKey = widget.cast.first.charKey;
    }
  }

  @override
  void dispose() {
    _narrationSplitTimer?.cancel();
    _sceneHeaderCtrl.dispose();
    _titleCtrl.dispose();
    _bodyCtrl.dispose();
    _bgUrlCtrl.dispose();
    _lockTimeCtrl.dispose();
    _lockDateCtrl.dispose();
    _wallpaperUrlCtrl.dispose();
    _musicTitleCtrl.dispose();
    _musicArtistCtrl.dispose();
    _notifTextCtrl.dispose();
    _notifTimeCtrl.dispose();
    _callStatusCtrl.dispose();
    _callDurationCtrl.dispose();
    _channelCtrl.dispose();
    _callCaptionCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_mode == 'lockscreen') return _buildLockscreenEditor();
    if (_mode == 'call') return _buildCallEditor();
    return _buildNarrationEditor();
  }

  Widget _buildNarrationEditor() {
    final nar = ClassicStudioLogic.extractNarrationDoc(_doc);
    final skin = ClassicStudioLogic.normalizeNarrationSkin(
      widget.panel['skin']?.toString(),
    );
    final fontStyle = (nar['fontStyle'] ?? 'sans').toString();
    final fontSize = (nar['fontSize'] ?? 'md').toString();
    final textAlign = (nar['textAlign'] ?? 'center').toString();
    final highlightColor = (nar['highlightColor'] ?? 'none').toString();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _sceneHeaderCtrl,
          decoration: const InputDecoration(
            labelText: 'Label Adegan (opsional)',
            border: OutlineInputBorder(),
            isDense: true,
          ),
          onChanged: (v) => widget.onPatchDoc({'sceneHeader': v}),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _titleCtrl,
          decoration: const InputDecoration(
            labelText: 'Judul Catatan (opsional)',
            border: OutlineInputBorder(),
            isDense: true,
          ),
          onChanged: (v) => widget.onPatchDoc({'title': v}),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _bodyCtrl,
          maxLines: 6,
          decoration: const InputDecoration(
            labelText: 'Isi Narasi / Catatan (auto-split bila panjang)',
            border: OutlineInputBorder(),
          ),
          onChanged: (v) {
            widget.onPatchDoc({'paragraphs': v});
            _narrationSplitTimer?.cancel();
            if (widget.autoSplitEnabled && widget.onAutoSplitNarration != null) {
              final cursor = _bodyCtrl.selection.baseOffset >= 0
                  ? _bodyCtrl.selection.baseOffset
                  : v.length;
              _narrationSplitTimer = Timer(
                const Duration(milliseconds: 1500),
                () {
                  if (!mounted) return;
                  final res = ClassicAutoSplit.autoSplitNarrationText(
                    v,
                    aspectRatio:
                        (widget.panel['aspect_ratio'] ?? '4:5').toString(),
                    cursorOffset: cursor,
                  );
                  if (res.pages.length > 1) {
                    widget.onAutoSplitNarration!(
                      res.pages,
                      res.cursorPageIndex,
                      res.cursorOffsetInPage,
                    );
                  }
                },
              );
            }
          },
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final fs in const [
              ('sans', 'Sans'),
              ('serif', 'Serif'),
              ('mono', 'Typewriter'),
            ])
              ChoiceChip(
                label: Text(fs.$2),
                selected: fontStyle == fs.$1,
                onSelected: (_) => widget.onPatchDoc({'fontStyle': fs.$1}),
              ),
            for (final sz in const ['sm', 'md', 'lg', 'xl'])
              ChoiceChip(
                label: Text(sz.toUpperCase()),
                selected: fontSize == sz,
                onSelected: (_) => widget.onPatchDoc({'fontSize': sz}),
              ),
            for (final al in const [
              ('left', 'Kiri'),
              ('center', 'Tengah'),
              ('right', 'Kanan'),
            ])
              ChoiceChip(
                label: Text(al.$2),
                selected: textAlign == al.$1,
                onSelected: (_) => widget.onPatchDoc({'textAlign': al.$1}),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final hl in const [
              ('none', 'Tanpa Stabilo'),
              ('yellow', 'Kuning'),
              ('pink', 'Pink'),
              ('green', 'Hijau'),
              ('blue', 'Biru'),
            ])
              FilterChip(
                label: Text(hl.$2),
                selected: highlightColor == hl.$1,
                onSelected: (_) => widget.onPatchDoc({'highlightColor': hl.$1}),
              ),
          ],
        ),
        if (skin == 'creative_bg') ...[
          const SizedBox(height: 8),
          TextField(
            controller: _bgUrlCtrl,
            decoration: const InputDecoration(
              labelText: 'URL Foto Latar Creative Canvas',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (v) => widget.onPatchDoc({'backgroundImage': v}),
          ),
        ],
      ],
    );
  }

  Widget _buildLockscreenEditor() {
    final lock = ClassicStudioLogic.extractLockscreenDoc(_doc);
    final mp = (lock['musicPlayer'] as Map).cast<String, dynamic>();
    final notifs = (lock['notifications'] as List).cast<Map<String, dynamic>>();
    final preset = (lock['wallpaperPreset'] ?? 'midnight').toString();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _lockTimeCtrl,
                decoration: const InputDecoration(
                  labelText: 'Jam Lockscreen',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                onChanged: (v) => widget.onPatchDoc({'lockTime': v}),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _lockDateCtrl,
                decoration: const InputDecoration(
                  labelText: 'Tanggal',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                onChanged: (v) => widget.onPatchDoc({'lockDate': v}),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          children: [
            for (final wp in const [
              ('midnight', 'Midnight'),
              ('sunset', 'Sunset'),
              ('lavender', 'Lavender'),
              ('noir', 'Noir'),
            ])
              ChoiceChip(
                label: Text(wp.$2),
                selected: preset == wp.$1,
                onSelected: (_) => widget.onPatchDoc({'wallpaperPreset': wp.$1}),
              ),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _wallpaperUrlCtrl,
          decoration: const InputDecoration(
            labelText: 'URL Wallpaper Kustom (opsional)',
            border: OutlineInputBorder(),
            isDense: true,
          ),
          onChanged: (v) => widget.onPatchDoc({'wallpaperUrl': v}),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Kartu Music Player'),
          value: mp['enabled'] == true,
          onChanged: (val) => widget.onPatchDoc({
            'musicPlayer': {
              ...mp,
              'enabled': val,
            },
          }),
        ),
        if (mp['enabled'] == true) ...[
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _musicTitleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Judul Lagu',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (v) => widget.onPatchDoc({
                    'musicPlayer': {...mp, 'title': v},
                  }),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _musicArtistCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Artis',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (v) => widget.onPatchDoc({
                    'musicPlayer': {...mp, 'artist': v},
                  }),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        Text(
          'Notifikasi Lockscreen (${notifs.length}/8)',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        for (var i = 0; i < notifs.length; i++)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(
              '${notifs[i]['app']} · ${notifs[i]['text']}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (i > 0)
                  IconButton(
                    icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                    onPressed: () {
                      final next = ClassicStudioLogic.reorderLockscreenNotification(
                        _doc,
                        i,
                        i - 1,
                      );
                      widget.onPatchDoc({'notifications': next['notifications']});
                    },
                  ),
                if (i < notifs.length - 1)
                  IconButton(
                    icon: const Icon(Icons.arrow_downward_rounded, size: 18),
                    onPressed: () {
                      final next = ClassicStudioLogic.reorderLockscreenNotification(
                        _doc,
                        i,
                        i + 1,
                      );
                      widget.onPatchDoc({'notifications': next['notifications']});
                    },
                  ),
                IconButton(
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  onPressed: () {
                    final copy = [...notifs]..removeAt(i);
                    widget.onPatchDoc({'notifications': copy});
                  },
                ),
              ],
            ),
          ),
        if (notifs.length < ClassicStudioLogic.maxNotificationsPerPanel) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              DropdownButton<String>(
                value: _notifApp,
                items: const [
                  DropdownMenuItem(value: 'imessage', child: Text('Messages')),
                  DropdownMenuItem(value: 'whatsapp', child: Text('WhatsApp')),
                  DropdownMenuItem(value: 'instagram', child: Text('Instagram')),
                  DropdownMenuItem(value: 'x', child: Text('X')),
                  DropdownMenuItem(value: 'tiktok', child: Text('TikTok')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _notifApp = v);
                },
              ),
              const SizedBox(width: 8),
              if (widget.cast.isNotEmpty)
                DropdownButton<String>(
                  value: widget.cast.any((c) => c.charKey == _notifSenderKey)
                      ? _notifSenderKey
                      : widget.cast.first.charKey,
                  items: [
                    for (final c in widget.cast)
                      DropdownMenuItem(
                        value: c.charKey,
                        child: Text(c.displayName),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _notifSenderKey = v);
                  },
                ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _notifTextCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Teks Notifikasi Baru',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: () {
                  final txt = _notifTextCtrl.text.trim();
                  if (txt.isEmpty) return;
                  final next = ClassicStudioLogic.upsertLockscreenNotification(
                    _doc,
                    {
                      'id': ClassicStudioLogic.makeUid('notif'),
                      'app': _notifApp,
                      'senderId': _notifSenderKey,
                      'text': txt,
                      'time': _notifTimeCtrl.text.trim().isEmpty
                          ? 'Baru saja'
                          : _notifTimeCtrl.text.trim(),
                    },
                  );
                  widget.onPatchDoc({'notifications': next['notifications']});
                  _notifTextCtrl.clear();
                },
                child: const Text('Tambah'),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildCallEditor() {
    final call = ClassicStudioLogic.extractCallDoc(_doc);
    final callSkin = ClassicStudioLogic.normalizeCallSkin(
      widget.panel['skin']?.toString(),
    );
    final selectedKeys =
        (call['participantKeys'] as List).cast<String>().toSet();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _callStatusCtrl,
                decoration: const InputDecoration(
                  labelText: 'Status Panggilan',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                onChanged: (v) => widget.onPatchDoc({'callStatus': v}),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _callDurationCtrl,
                decoration: const InputDecoration(
                  labelText: 'Durasi',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                onChanged: (v) => widget.onPatchDoc({'callDuration': v}),
              ),
            ),
          ],
        ),
        if (callSkin == 'discord_call') ...[
          const SizedBox(height: 8),
          TextField(
            controller: _channelCtrl,
            decoration: const InputDecoration(
              labelText: 'Nama Discord Voice Channel',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (v) => widget.onPatchDoc({'channelName': v}),
          ),
        ],
        const SizedBox(height: 8),
        TextField(
          controller: _callCaptionCtrl,
          decoration: const InputDecoration(
            labelText: 'Dialog Singkat di Layar Panggilan',
            border: OutlineInputBorder(),
            isDense: true,
          ),
          onChanged: (v) => widget.onPatchDoc({'caption': v}),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Mikrofon Dibisukan'),
          value: call['micMuted'] == true,
          onChanged: (v) => widget.onPatchDoc({'micMuted': v}),
        ),
        const Text(
          'Peserta Panggilan (Maks 6)',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final c in widget.cast)
              FilterChip(
                label: Text(c.displayName),
                selected: selectedKeys.contains(c.charKey),
                onSelected: (checked) {
                  final next = {...selectedKeys};
                  if (checked) {
                    if (next.length < ClassicStudioLogic.maxCallParticipants) {
                      next.add(c.charKey);
                    }
                  } else if (next.length > 1) {
                    next.remove(c.charKey);
                  }
                  widget.onPatchDoc({'participantKeys': next.toList()});
                },
              ),
          ],
        ),
      ],
    );
  }
}

