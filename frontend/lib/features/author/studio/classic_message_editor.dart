import 'package:flutter/material.dart';
import 'package:au_reader/core/services/image_service.dart';
import '../modern/modern_editors.dart';
import 'classic_fase6_logic.dart';
import 'classic_studio_logic.dart';

Future<Map<String, dynamic>?> showClassicRichMessageEditor(
  BuildContext context, {
  required Map<String, dynamic> message,
  required List<ClassicCastMember> cast,
  required List<Map<String, dynamic>> messages,
}) {
  return showModalBottomSheet<Map<String, dynamic>>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _ClassicRichMessageEditor(
      message: message,
      cast: cast,
      messages: messages,
    ),
  );
}

class _ClassicRichMessageEditor extends StatefulWidget {
  const _ClassicRichMessageEditor({
    required this.message,
    required this.cast,
    required this.messages,
  });
  final Map<String, dynamic> message;
  final List<ClassicCastMember> cast;
  final List<Map<String, dynamic>> messages;
  @override
  State<_ClassicRichMessageEditor> createState() =>
      _ClassicRichMessageEditorState();
}

class _ClassicRichMessageEditorState extends State<_ClassicRichMessageEditor> {
  late Map<String, dynamic> draft;
  bool _uploadingStoryImage = false;

  @override
  void initState() {
    super.initState();
    draft = ClassicStudioLogic.cloneMap(widget.message);
  }

  void patch(Map<String, dynamic> value) =>
      setState(() => draft = {...draft, ...value});

  void _patchStoryReply(Map<String, dynamic> updates) {
    final current = (draft['storyReply'] as Map?)?.cast<String, dynamic>() ??
        <String, dynamic>{
          'platform': 'ig_story',
          'authorName': widget.cast.isNotEmpty
              ? widget.cast.first.displayName
              : 'Sena',
          'caption': 'Hujan belum berhenti.',
          'imageUrl': '',
          'bgPreset': 'senja',
        };
    patch({'storyReply': {...current, ...updates}});
  }

  Future<void> _pickStoryReplyImage() async {
    setState(() => _uploadingStoryImage = true);
    try {
      final url = await ImageService.pickAndUploadToR2();
      if (url != null && url.isNotEmpty && mounted) {
        _patchStoryReply({'imageUrl': ClassicFase6Logic.sanitizeMediaUrl(url)});
      }
    } finally {
      if (mounted) setState(() => _uploadingStoryImage = false);
    }
  }
  @override
  Widget build(BuildContext context) {
    final senders = {
      'me': 'Kamu',
      for (final c in widget.cast) c.charKey: c.displayName,
    };
    final sender = '${draft['senderId'] ?? 'me'}';
    if (!senders.containsKey(sender)) {
      senders[sender] = '${draft['sender'] ?? sender}';
    }
    final kind = '${draft['kind'] ?? 'text'}';
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          8,
          16,
          MediaQuery.viewInsetsOf(context).bottom + 12,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Edit pesan',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 19),
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Batal'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, draft),
                  child: const Text('Simpan'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: sender,
                      decoration: const InputDecoration(labelText: 'Pengirim'),
                      items: senders.entries
                          .map(
                            (e) => DropdownMenuItem(
                              value: e.key,
                              child: Text(e.value),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) {
                          patch({
                            'senderId': v,
                            'sender': senders[v],
                            'isMe': v == 'me',
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: kind,
                      decoration: const InputDecoration(
                        labelText: 'Jenis pesan',
                      ),
                      items: const [
                        DropdownMenuItem(value: 'text', child: Text('Teks')),
                        DropdownMenuItem(
                          value: 'voice',
                          child: Text('Voice note'),
                        ),
                        DropdownMenuItem(
                          value: 'separator',
                          child: Text('Pemisah waktu'),
                        ),
                        DropdownMenuItem(
                          value: 'typing',
                          child: Text('Sedang mengetik'),
                        ),
                        DropdownMenuItem(
                          value: 'call_pill',
                          child: Text('Panggilan'),
                        ),
                      ],
                      onChanged: (v) => patch({'kind': v}),
                    ),
                    const SizedBox(height: 12),
                    ModernField(
                      label: 'Isi pesan',
                      value: draft['text'],
                      lines: 3,
                      onChanged: (v) => patch({'text': v}),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: ModernField(
                            label: 'Waktu',
                            value: draft['time'],
                            onChanged: (v) => patch({'time': v}),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue:
                                [
                                  'sent',
                                  'delivered',
                                  'read',
                                  'unsent',
                                ].contains(draft['status'])
                                ? draft['status']
                                : 'read',
                            decoration: const InputDecoration(
                              labelText: 'Status',
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: 'sent',
                                child: Text('Terkirim'),
                              ),
                              DropdownMenuItem(
                                value: 'delivered',
                                child: Text('Diterima'),
                              ),
                              DropdownMenuItem(
                                value: 'read',
                                child: Text('Dibaca'),
                              ),
                              DropdownMenuItem(
                                value: 'unsent',
                                child: Text('Dibatalkan'),
                              ),
                            ],
                            onChanged: (v) => patch({'status': v}),
                          ),
                        ),
                      ],
                    ),
                    DropdownButtonFormField<String>(
                      initialValue: (draft['replyToId'] ?? '').toString(),
                      decoration: const InputDecoration(
                        labelText: 'Balas pesan',
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: '',
                          child: Text('Tanpa balasan'),
                        ),
                        for (final m in widget.messages)
                          if (m['id'] != draft['id'])
                            DropdownMenuItem(
                              value: '${m['id']}',
                              child: Text(
                                '${m['sender'] ?? ''}: ${m['text'] ?? ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                      ],
                      onChanged: (v) {
                        final target = widget.messages
                            .where((m) => m['id'] == v)
                            .firstOrNull;
                        patch({
                          'replyToId': v,
                          'replyToSender': target?['sender'] ?? '',
                          'replyToText': target?['text'] ?? '',
                          'replyTo': target == null
                              ? null
                              : {
                                  'sender': target['sender'],
                                  'text': target['text'],
                                },
                          'reply': target == null
                              ? null
                              : {
                                  'sender': target['sender'],
                                  'text': target['text'],
                                },
                        });
                      },
                    ),
                    const SizedBox(height: 10),
                    _buildStoryReplySection(),
                    const SizedBox(height: 12),
                    ModernField(
                      label: 'Reaksi',
                      value: draft['reaction'],
                      onChanged: (v) => patch({'reaction': v}),
                    ),
                    SwitchListTile(
                      title: const Text('Pesan telah diedit'),
                      value: draft['edited'] == true,
                      onChanged: (v) => patch({'edited': v}),
                    ),
                    if (kind == 'voice') ...[
                      ModernField(
                        label: 'Durasi voice note',
                        value:
                            draft['duration'] ??
                            draft['voiceDuration'] ??
                            '0:12',
                        onChanged: (v) =>
                            patch({'duration': v, 'voiceDuration': v}),
                      ),
                      ModernContentEditor(
                        name: 'audio_url',
                        value: draft['audio_url'] ?? '',
                        onChanged: (v) => patch({'audio_url': v}),
                      ),
                    ],
                    ModernContentEditor(
                      name: 'photos',
                      value: draft['photos'] is List
                          ? draft['photos']
                          : <dynamic>[],
                      onChanged: (v) => patch({
                        'photos': (v as List)
                            .map(
                              (item) => item is String
                                  ? item
                                  : (item as Map)['url'] ??
                                        (item)['image_url'] ??
                                        '',
                            )
                            .where((url) => url.toString().isNotEmpty)
                            .toList(),
                      }),
                    ),
                    DropdownButtonFormField<String>(
                      initialValue: draft['bubbleColor'] ?? 'auto',
                      decoration: const InputDecoration(
                        labelText: 'Warna bubble',
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'auto',
                          child: Text('Otomatis'),
                        ),
                        DropdownMenuItem(value: 'blue', child: Text('Biru')),
                        DropdownMenuItem(value: 'green', child: Text('Hijau')),
                        DropdownMenuItem(value: 'gray', child: Text('Abu-abu')),
                      ],
                      onChanged: (v) => patch({'bubbleColor': v}),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStoryReplySection() {
    final storyReply = (draft['storyReply'] as Map?)?.cast<String, dynamic>();
    final enabled = storyReply != null;
    final platform = (storyReply?['platform'] ?? 'ig_story').toString() ==
            'wa_status'
        ? 'wa_status'
        : 'ig_story';
    final bgPreset = resolveClassicStoryBgPreset(storyReply?['bgPreset']).id;
    final imageUrl = (storyReply?['imageUrl'] ?? '').toString();

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1E2A),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: enabled ? const Color(0xFFF59E0B) : Colors.white12,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile.adaptive(
            key: const Key('classic_msg_story_reply_switch'),
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Balas Story / Status',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
            ),
            subtitle: const Text(
              'Sematkan kartu pratinjau Story IG atau Status WA di dalam bubble chat',
              style: TextStyle(fontSize: 11.5),
            ),
            value: enabled,
            onChanged: (v) {
              if (!v) {
                setState(() {
                  final next = ClassicStudioLogic.cloneMap(draft);
                  next.remove('storyReply');
                  draft = next;
                });
              } else {
                _patchStoryReply({
                  'platform': 'ig_story',
                  'authorName': widget.cast.isNotEmpty
                      ? widget.cast.first.displayName
                      : 'Sena',
                  'caption': 'Hujan belum berhenti.',
                  'bgPreset': 'senja',
                });
              }
            },
          ),
          if (enabled) ...[
            const SizedBox(height: 6),
            SizedBox(
              height: 48,
              child: SegmentedButton<String>(
                key: const Key('classic_msg_story_platform_toggle'),
                segments: const [
                  ButtonSegment(value: 'ig_story', label: Text('Story IG')),
                  ButtonSegment(value: 'wa_status', label: Text('Status WA')),
                ],
                selected: {platform},
                onSelectionChanged: (sel) {
                  if (sel.isNotEmpty) {
                    _patchStoryReply({'platform': sel.first});
                  }
                },
              ),
            ),
            if (widget.cast.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final c in widget.cast)
                    ActionChip(
                      label: Text(c.displayName),
                      onPressed: () =>
                          _patchStoryReply({'authorName': c.displayName}),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            ModernField(
              label: 'Nama pemilik Story / Status',
              value: storyReply['authorName'] ?? '',
              onChanged: (v) => _patchStoryReply({'authorName': v}),
            ),
            ModernField(
              label: 'Caption / teks Story',
              value: storyReply['caption'] ?? '',
              lines: 2,
              onChanged: (v) => _patchStoryReply({'caption': v}),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final preset in classicStoryBgPresets)
                  ChoiceChip(
                    avatar: Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: preset.colors.map(Color.new).toList(),
                        ),
                      ),
                    ),
                    label: Text(preset.labelId),
                    selected: bgPreset == preset.id,
                    onSelected: (_) =>
                        _patchStoryReply({'bgPreset': preset.id}),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                  ),
                  onPressed:
                      _uploadingStoryImage ? null : _pickStoryReplyImage,
                  icon: const Icon(Icons.add_photo_alternate_outlined, size: 16),
                  label: Text(
                    _uploadingStoryImage
                        ? 'Mengunggah...'
                        : (imageUrl.isNotEmpty
                              ? 'Ganti Foto Story'
                              : 'Foto Story (Opsional)'),
                  ),
                ),
                if (imageUrl.isNotEmpty)
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFFF87171),
                      minimumSize: const Size(0, 48),
                    ),
                    onPressed: () => _patchStoryReply({'imageUrl': ''}),
                    icon: const Icon(Icons.delete_outline, size: 16),
                    label: const Text('Hapus Foto'),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
