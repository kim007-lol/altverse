import 'package:flutter/material.dart';

import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/core/services/image_service.dart';
import 'classic_fase6_logic.dart';
import 'classic_studio_logic.dart';

class ClassicFase6EditorPanel extends StatefulWidget {
  const ClassicFase6EditorPanel({
    super.key,
    required this.panel,
    required this.cast,
    required this.onPatchDoc,
    required this.onChangeSkin,
  });

  final Map<String, dynamic> panel;
  final List<ClassicCastMember> cast;
  final ValueChanged<Map<String, dynamic>> onPatchDoc;
  final ValueChanged<String> onChangeSkin;

  @override
  State<ClassicFase6EditorPanel> createState() => _ClassicFase6EditorPanelState();
}

class _ClassicFase6EditorPanelState extends State<ClassicFase6EditorPanel> {
  bool _uploading = false;

  String get _mode =>
      ClassicFase6Logic.defaultModeForSkin(widget.panel['skin']?.toString()) ??
      (widget.panel['mode'] ?? 'profile').toString();

  String get _skin =>
      ClassicFase6Logic.normalizeSkin(widget.panel['skin']?.toString(), mode: _mode);

  Map<String, dynamic> get _doc =>
      (widget.panel['doc_json'] as Map?)?.cast<String, dynamic>() ?? const {};

  Future<void> _uploadField(String fieldKey) async {
    final file = await ImageService.pickForUpload();
    if (file == null) return;
    setState(() => _uploading = true);
    try {
      final res = await ApiService.uploadMedia(file);
      final path = res.payload is Map ? res.payload['path']?.toString() : null;
      if (res.success && path != null && path.isNotEmpty) {
        widget.onPatchDoc({fieldKey: ClassicFase6Logic.sanitizeMediaUrl(path)});
      }
    } finally {
      ImageService.cleanupTemp([file]);
      if (mounted) setState(() => _uploading = false);
    }
  }

  InputDecoration _dec(String label) => InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Colors.white70, fontSize: 12),
        enabledBorder: const OutlineInputBorder(borderSide: BorderSide(color: Colors.white24)),
        focusedBorder: const OutlineInputBorder(borderSide: BorderSide(color: Color(0xFF818CF8))),
        isDense: true,
      );

  Widget _field(String label, String value, ValueChanged<String> onChanged, {int maxLines = 1}) {
    return TextFormField(
      key: ValueKey('${widget.panel['client_uid']}_${_skin}_$label'),
      initialValue: value,
      maxLines: maxLines,
      style: const TextStyle(color: Colors.white, fontSize: 13),
      decoration: _dec(label),
      onChanged: onChanged,
    );
  }

  @override
  Widget build(BuildContext context) {
    final skins = ClassicFase6Logic.skinOptionsForMode(_mode);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF151822),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<String>(
            initialValue: _skin,
            dropdownColor: const Color(0xFF1C202B),
            style: const TextStyle(color: Colors.white, fontSize: 13),
            decoration: _dec('Skin Mode $_mode'),
            items: skins
                .map((s) => DropdownMenuItem(value: s['id'], child: Text(s['label'] ?? s['id']!)))
                .toList(),
            onChanged: (v) {
              if (v != null) widget.onChangeSkin(v);
            },
          ),
          if (widget.cast.isNotEmpty &&
              (_mode == 'profile' || _mode == 'story' || _mode == 'live' || _mode == 'story_notes')) ...[
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              dropdownColor: const Color(0xFF1C202B),
              style: const TextStyle(color: Colors.white, fontSize: 13),
              decoration: _dec('Isi dari Cast Seri'),
              items: widget.cast
                  .map((c) => DropdownMenuItem(value: c.charKey, child: Text(c.displayName)))
                  .toList(),
              onChanged: (charKey) {
                final found = widget.cast.where((c) => c.charKey == charKey).firstOrNull;
                if (found == null) return;
                final h = '@${found.handle.replaceFirst(RegExp(r'^@'), '')}';
                final a = ClassicFase6Logic.sanitizeMediaUrl(found.avatarUrl);
                if (_mode == 'live') {
                  widget.onPatchDoc({'hostName': found.displayName, 'hostHandle': h, 'hostAvatarUrl': a});
                } else if (_mode == 'story_notes') {
                  widget.onPatchDoc({'targetName': found.displayName, 'headerHandle': h.replaceFirst(RegExp(r'^@'), ''), 'targetAvatarUrl': a});
                } else {
                  widget.onPatchDoc({
                    'characterKey': found.charKey,
                    'displayName': found.displayName,
                    'handle': h,
                    'avatarUrl': a,
                    'verifiedTier': found.verifiedTier,
                  });
                }
              },
            ),
          ],
          const SizedBox(height: 10),
          if (_mode == 'profile') ..._profileFields(),
          if (_mode == 'story') ..._storyFields(),
          if (_mode == 'story_notes') ..._notesFields(),
          if (_mode == 'live') ..._liveFields(),
          if (_mode == 'inbox') ..._inboxFields(),
          if (_mode == 'corpo') ..._corpoFields(),
        ],
      ),
    );
  }

  List<Widget> _profileFields() {
    final d = ClassicFase6Logic.extractProfileDoc(_doc);
    return [
      _field('Nama Tampilan', d['displayName'].toString(), (v) => widget.onPatchDoc({'displayName': v})),
      const SizedBox(height: 8),
      _field('Handle (@...)', d['handle'].toString(), (v) => widget.onPatchDoc({'handle': v})),
      const SizedBox(height: 8),
      _field('Bio Profil', d['bio'].toString(), (v) => widget.onPatchDoc({'bio': v}), maxLines: 2),
      const SizedBox(height: 8),
      _field('Followers', d['followersCount'].toString(), (v) => widget.onPatchDoc({'followersCount': v})),
      if (_skin == 'x_profile') ...[
        const SizedBox(height: 8),
        _field('Pinned Post', d['pinnedText'].toString(), (v) => widget.onPatchDoc({'pinnedText': v}), maxLines: 2),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _uploading ? null : () => _uploadField('bannerUrl'),
          icon: const Icon(Icons.image_outlined, size: 16),
          label: Text(_uploading ? 'Mengunggah...' : 'Upload Banner X'),
        ),
      ],
    ];
  }

  List<Widget> _storyFields() {
    final d = ClassicFase6Logic.extractStoryDoc(_doc);
    return [
      _field('Nama Akun', d['displayName'].toString(), (v) => widget.onPatchDoc({'displayName': v})),
      const SizedBox(height: 8),
      _field('Caption Story', d['caption'].toString(), (v) => widget.onPatchDoc({'caption': v}), maxLines: 2),
      const SizedBox(height: 8),
      _field('Judul Lagu', d['musicTitle'].toString(), (v) => widget.onPatchDoc({'musicTitle': v})),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        children: [
          OutlinedButton.icon(
            onPressed: _uploading ? null : () => _uploadField('mediaUrl'),
            icon: const Icon(Icons.upload_file_rounded, size: 16),
            label: Text(_uploading ? 'Mengunggah...' : 'Foto Utama'),
          ),
          if (_skin == 'bereal_dual')
            OutlinedButton.icon(
              onPressed: _uploading ? null : () => _uploadField('frontCameraUrl'),
              icon: const Icon(Icons.camera_front_outlined, size: 16),
              label: const Text('Selfie PiP'),
            ),
        ],
      ),
    ];
  }

  List<Widget> _notesFields() {
    final d = ClassicFase6Logic.extractStoryNotesDoc(_doc);
    final notes = (d['notes'] as List).cast<Map<String, dynamic>>();
    return [
      _field('Username Pemilik', d['headerHandle'].toString(), (v) => widget.onPatchDoc({'headerHandle': v})),
      if (_skin == 'ig_note_reply') ...[
        const SizedBox(height: 8),
        _field('Target Note', d['targetNote'].toString(), (v) => widget.onPatchDoc({'targetNote': v})),
        const SizedBox(height: 8),
        _field('Balasan Note', d['replyText'].toString(), (v) => widget.onPatchDoc({'replyText': v})),
      ],
      const SizedBox(height: 8),
      ElevatedButton.icon(
        onPressed: notes.length >= ClassicFase6Logic.maxNotes
            ? null
            : () {
                final updated = [
                  ...notes,
                  {'id': ClassicStudioLogic.makeUid('nt'), 'name': 'Tokoh', 'note': 'Masih melek.', 'avatarUrl': ''},
                ];
                widget.onPatchDoc({'notes': updated});
              },
        icon: const Icon(Icons.add, size: 16),
        label: Text('Tambah Note (${notes.length}/${ClassicFase6Logic.maxNotes})'),
      ),
    ];
  }

  List<Widget> _liveFields() {
    final d = ClassicFase6Logic.extractLiveDoc(_doc);
    final comments = (d['liveComments'] as List).cast<Map<String, dynamic>>();
    return [
      _field('Nama Host', d['hostName'].toString(), (v) => widget.onPatchDoc({'hostName': v})),
      const SizedBox(height: 8),
      _field('Penonton (cth 4.8K)', d['viewerCount'].toString(), (v) => widget.onPatchDoc({'viewerCount': v})),
      const SizedBox(height: 8),
      _field('Judul Live', d['titleText'].toString(), (v) => widget.onPatchDoc({'titleText': v})),
      const SizedBox(height: 8),
      Row(
        children: [
          OutlinedButton.icon(
            onPressed: _uploading ? null : () => _uploadField('mainMediaUrl'),
            icon: const Icon(Icons.photo_outlined, size: 16),
            label: Text(_uploading ? '...' : 'Foto Live'),
          ),
          const SizedBox(width: 8),
          ElevatedButton.icon(
            onPressed: comments.length >= ClassicFase6Logic.maxLiveComments
                ? null
                : () {
                    final next = [
                      ...comments,
                      {'id': ClassicStudioLogic.makeUid('lc'), 'author': 'pembaca', 'text': 'Halo kak!'},
                    ];
                    widget.onPatchDoc({'liveComments': next});
                  },
            icon: const Icon(Icons.add_comment_outlined, size: 16),
            label: Text('+ Komentar (${comments.length})'),
          ),
        ],
      ),
    ];
  }

  List<Widget> _inboxFields() {
    final d = ClassicFase6Logic.extractInboxDoc(_doc);
    final rows = (d['inboxRows'] as List).cast<Map<String, dynamic>>();
    return [
      _field('Handle Pemilik', d['ownerHandle'].toString(), (v) => widget.onPatchDoc({'ownerHandle': v})),
      const SizedBox(height: 8),
      ElevatedButton.icon(
        onPressed: rows.length >= ClassicFase6Logic.maxInboxRows
            ? null
            : () {
                final next = [
                  ...rows,
                  {
                    'id': ClassicStudioLogic.makeUid('ib'),
                    'name': 'Kontak Baru',
                    'handle': '@kontak',
                    'avatarUrl': '',
                    'preview': 'Kamu di mana sekarang?',
                    'timeText': 'Baru saja',
                    'unreadCount': 1,
                  },
                ];
                widget.onPatchDoc({'inboxRows': next});
              },
        icon: const Icon(Icons.add, size: 16),
        label: Text('Tambah Baris Inbox (${rows.length}/${ClassicFase6Logic.maxInboxRows})'),
      ),
    ];
  }

  List<Widget> _corpoFields() {
    final d = ClassicFase6Logic.extractCorpoDoc(_doc);
    final emails = (d['emails'] as List).cast<Map<String, dynamic>>();
    final first = emails.isNotEmpty ? emails.first : null;
    return [
      _field(
        _skin == 'teams_work_chat' ? 'Nama Channel' : 'Subjek Email',
        (_skin == 'teams_work_chat' ? d['channelTitle'] : d['subject']).toString(),
        (v) => widget.onPatchDoc({_skin == 'teams_work_chat' ? 'channelTitle' : 'subject': v}),
      ),
      if (first != null) ...[
        const SizedBox(height: 8),
        _field(
          'Pengirim Utama',
          first['senderName'].toString(),
          (v) {
            final next = [...emails];
            next[0] = {...first, 'senderName': v};
            widget.onPatchDoc({'emails': next});
          },
        ),
        const SizedBox(height: 8),
        _field(
          'Isi Pesan / Email',
          first['body'].toString(),
          (v) {
            final next = [...emails];
            next[0] = {...first, 'body': v};
            widget.onPatchDoc({'emails': next});
          },
          maxLines: 3,
        ),
      ],
    ];
  }
}
