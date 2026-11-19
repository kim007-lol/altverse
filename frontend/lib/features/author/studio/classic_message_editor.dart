import 'package:flutter/material.dart';
import '../modern/modern_editors.dart';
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
  @override
  void initState() {
    super.initState();
    draft = ClassicStudioLogic.cloneMap(widget.message);
  }

  void patch(Map<String, dynamic> value) =>
      setState(() => draft = {...draft, ...value});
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
}
