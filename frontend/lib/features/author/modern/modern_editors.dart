import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/image_service.dart';
import 'modern_document.dart';
import 'modern_errors.dart';

const modernAppNames = <String, String>{
  'chat': 'Chat Utama (otomatis)',
  'whatsapp': 'WhatsApp',
  'line': 'LINE',
  'kakao': 'KakaoTalk',
  'imessage': 'Messages',
  'instagram': 'Instagram',
  'social': 'X',
  'notes': 'Notes',
  'photos': 'Photos',
  'mail': 'Mail',
  'maps': 'Maps',
  'clock': 'Clock',
  'music': 'Music',
  'phone': 'Phone',
  'camera': 'Camera',
  'browser': 'Safari',
  'weather': 'Weather',
  'calendar': 'Calendar',
  'voice': 'Voice Memos',
  'journal': 'Journal',
  'tiktok': 'TikTok',
  'youtube': 'YouTube',
  'shopee': 'Shopee',
  'bank': 'Bank / Dompet fiktif',
  'wallet': 'Dompet fiktif',
  'facetime': 'FaceTime',
};
const modernSceneNames = <String, String>{
  'chat': 'Percakapan',
  'narasi': 'Narasi',
  'choice': 'Pilihan bercabang',
  'photo': 'Foto',
  'send_photo': 'Kirim foto',
  'note_unlock': 'Buka catatan terkunci',
  'call': 'Panggilan suara',
  'post_on_x': 'Tulis post X',
  'write_note': 'Tulis catatan',
  'open_instagram': 'Instagram',
  'mail': 'Email',
  'ending': 'Akhir cerita',
  'blackout': 'Layar padam',
  'facetime': 'Panggilan video',
  'bank': 'Catatan transaksi fiksi',
  'youtube': 'Video',
  'shopee': 'Paket fiktif',
};

String _sceneChipSummary(Map<String, dynamic> scene) {
  final type = '${scene['type'] ?? 'chat'}';
  switch (type) {
    case 'chat':
      final msgs = scene['messages'] is List ? scene['messages'] as List : const [];
      return msgs.isEmpty ? 'kosong' : '${msgs.length} pesan';
    case 'choice':
      final choices = scene['choices'] is List ? scene['choices'] as List : const [];
      return '${choices.length} pilihan';
    case 'narasi':
      final text = '${scene['text'] ?? ''}'.trim();
      if (text.isEmpty) return 'narasi';
      return text.length > 18 ? '${text.substring(0, 18)}...' : text;
    case 'note_unlock':
      return 'terkunci PIN';
    case 'ending':
      return 'penutup';
    case 'blackout':
      return 'padam';
    case 'call':
      return 'telepon';
    case 'facetime':
      return 'video call';
    case 'photo':
    case 'send_photo':
      return 'foto';
    case 'post_on_x':
      return 'post X';
    case 'write_note':
      return 'catatan';
    case 'open_instagram':
      return 'Instagram';
    case 'mail':
      return 'email';
    case 'youtube':
      return 'video';
    case 'shopee':
      return 'paket';
    case 'bank':
      return 'transaksi';
    default:
      return modernSceneNames[type] ?? '';
  }
}
const _labels = <String, String>{
  'id': 'ID tetap',
  'title': 'Judul',
  'text': 'Pesan',
  'body': 'Isi',
  'name': 'Nama',
  'username': 'Username',
  'handle': 'Username',
  'avatar': 'Foto profil',
  'bio': 'Bio',
  'sender': 'Pengirim',
  'contact': 'Kontak',
  'summary': 'Ringkasan',
  'description': 'Deskripsi',
  'image_url': 'Gambar',
  'media_url': 'Lampiran',
  'audio_url': 'Audio',
  'video_url': 'Video',
  'url': 'URL',
  'time': 'Waktu',
  'delay_ms': 'Jeda (milidetik)',
  'reply_time': 'Waktu balasan',
  'drafts': 'Draf ketik lalu hapus',
  'transition_text': 'Teks transisi',
  'sound_effect': 'Efek suara',
  'presentation': 'Bentuk ending',
  'target': 'ID catatan / postingan / kontak',
  'min_points': 'Poin minimum',
  'max_points': 'Poin maksimum',
  'responses': 'Balasan setelah pilihan',
  'point': 'Pengaruh ending',
  'to': 'Tujuan',
  'posts': 'Postingan',
  'stories': 'Stories',
  'reels': 'Reels',
  'conversations': 'Percakapan',
  'history': 'Riwayat',
  'today': 'Hari ini',
  'messages': 'Pesan',
  'profiles': 'Profil',
  'notifications': 'Notifikasi',
  'linked_posts': 'Postingan terkait',
  'sections': 'Album',
  'saved_story': 'Cerita tersimpan',
  'places': 'Tempat',
  'recents': 'Terakhir dibuka',
  'alarms': 'Alarm',
  'world_clocks': 'Jam dunia',
  'tracks': 'Lagu',
  'playlist_url': 'Tautan playlist',
  'note': 'Catatan',
  'calls': 'Riwayat panggilan',
  'busy': 'Saat sibuk',
  'declined': 'Saat ditolak',
  'after': 'Setelah panggilan',
  'other': 'Kontak lain',
  'photo': 'Foto',
  'video_asset': 'Video',
  'articles': 'Artikel',
  'searches': 'Pencarian',
  'city': 'Kota',
  'temperature': 'Suhu',
  'condition': 'Kondisi',
  'hourly': 'Per jam',
  'daily': 'Per hari',
  'sunrise': 'Matahari terbit',
  'sunset': 'Matahari terbenam',
  'events': 'Agenda',
  'followers': 'Pengikut',
  'following': 'Mengikuti',
  'likes': 'Suka',
  'comments': 'Komentar',
  'locked': 'Terkunci',
  'caption': 'Keterangan',
  'from': 'Dari',
  'subject': 'Subjek',
  'direction': 'Arah email',
  'attachments': 'Lampiran',
  'amount': 'Jumlah',
  'balance': 'Saldo',
  'transactions': 'Transaksi',
  'orders': 'Pesanan',
  'products': 'Produk',
  'duration': 'Durasi',
  'media_labels': 'Label media',
};

Map<String, dynamic> modernAppSeed(String app) => switch (app) {
  'chat' => {
    'app': 'whatsapp',
    'conversations': <String, dynamic>{},
    'secondary_conversations': <String, dynamic>{},
    'history': <dynamic>[],
    'media_labels': <String, dynamic>{},
  },
  'instagram' => {
    'username': '',
    'name': '',
    'bio': '',
    'avatar': '',
    'followers': 0,
    'following': 0,
    'posts': <dynamic>[],
    'stories': <dynamic>[],
    'reels': <dynamic>[],
  },
  'social' => {
    'self': '',
    'posts': <dynamic>[],
    'profiles': <dynamic>[],
    'messages': <dynamic>[],
    'notifications': <dynamic>[],
    'linked_posts': <dynamic>[],
  },
  'mail' => {'messages': <dynamic>[]},
  'maps' => {'places': <dynamic>[], 'recents': <dynamic>[]},
  'clock' => {'alarms': <dynamic>[], 'world_clocks': <dynamic>[]},
  'voice' => {'memos': <dynamic>[]},
  'journal' => {'entries': <dynamic>[]},
  'music' => {
    'title': '',
    'note': '',
    'tracks': <dynamic>[],
    'playlist_url': '',
  },
  'phone' => {
    'calls': <dynamic>[],
    'busy': <dynamic>[],
    'declined': <dynamic>[],
    'after': <dynamic>[],
    'other': <String, dynamic>{},
  },
  'facetime' => {'calls': <dynamic>[]},
  'wallet' => {'items': <dynamic>[]},
  'camera' => {'photo': '', 'video_asset': '', 'start': 0},
  'photos' => {'sections': <dynamic>[], 'saved_story': ''},
  'browser' => {'articles': <dynamic>[], 'searches': <dynamic>[]},
  'weather' => {
    'city': '',
    'temperature': 24,
    'condition': '',
    'summary': '',
    'sunrise': '',
    'sunset': '',
    'feels_like': 24,
    'humidity': 60,
    'wind': 8,
    'uv': 0,
    'high': 28,
    'low': 22,
    'precipitation': 0,
    'hourly': <dynamic>[],
    'daily': <dynamic>[],
  },
  'calendar' => {'year': 2026, 'month': 11, 'events': <dynamic>[]},
  'bank' => {'name': '', 'balance': '', 'transactions': <dynamic>[]},
  'shopee' => {'products': <dynamic>[], 'orders': <dynamic>[]},
  'youtube' || 'tiktok' => {'name': '', 'bio': '', 'posts': <dynamic>[]},
  _ => {'items': <dynamic>[]},
};

dynamic modernItemSeed(String key) => switch (key) {
  'mail' => {
    'id': modernId('mail'),
    'from': '',
    'to': '',
    'subject': '',
    'body': '',
    'direction': 'receive',
    'date': '',
    'unread': true,
    'attachments': <dynamic>[],
  },
  'after' || 'lines' => ['them', ''],
  'messages' || 'history' || 'today' || 'responses' => {
    'sender': 'them',
    'text': '',
    'time': '',
    'media_url': '',
    'delay_ms': 0,
  },
  'posts' || 'stories' || 'reels' => {
    'id': modernId('post'),
    'handle': '',
    'caption': '',
    'image_url': '',
    'video_url': '',
    'likes': 0,
    'comments': <dynamic>[],
  },
  'sections' => {
    'id': modernId('album'),
    'title': 'Album',
    'photos': <dynamic>[],
  },
  'notes' ||
  'items' => {'id': modernId('item'), 'title': '', 'body': '', 'locked': false},
  'photos' || 'attachments' => {'url': '', 'caption': ''},
  'places' => {
    'id': modernId('place'),
    'name': '',
    'address': '',
    'description': '',
  },
  'articles' => {'id': modernId('article'), 'title': '', 'url': '', 'body': ''},
  'alarms' => {'time': '09:41', 'title': '', 'enabled': true},
  'world_clocks' => {'city': '', 'time': '09:41'},
  'memos' => {
    'id': modernId('memo'),
    'title': '',
    'audio_url': '',
    'transcript': '',
    'duration': 0,
  },
  'entries' => {'id': modernId('entry'), 'title': '', 'date': '', 'body': ''},
  'tracks' => {'title': '', 'artist': '', 'audio_url': '', 'duration': ''},
  'events' => {
    'date': '',
    'time': '',
    'title': '',
    'description': '',
    'all_day': false,
  },
  'hourly' || 'daily' => {'time': '', 'temperature': '', 'condition': ''},
  'calls' => {
    'contact': '',
    'time': '',
    'direction': 'incoming',
    'duration': '',
  },
  'transactions' => {'title': '', 'amount': '', 'time': '', 'body': ''},
  'products' || 'orders' => {
    'id': modernId('order'),
    'title': '',
    'image_url': '',
    'price': '',
    'status': '',
    'body': '',
  },
  'profiles' => {
    'id': modernId('profile'),
    'name': '',
    'handle': '',
    'bio': '',
    'avatar': '',
  },
  'notifications' => {'title': '', 'body': '', 'time': ''},
  _ => '',
};

class ModernField extends StatefulWidget {
  const ModernField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.lines = 1,
    this.numeric = false,
  });
  final String label;
  final dynamic value;
  final ValueChanged<String> onChanged;
  final int lines;
  final bool numeric;
  @override
  State<ModernField> createState() => _ModernFieldState();
}

class _ModernFieldState extends State<ModernField> {
  late final TextEditingController _controller;
  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: '${widget.value ?? ''}');
  }

  @override
  void didUpdateWidget(covariant ModernField old) {
    super.didUpdateWidget(old);
    final next = '${widget.value ?? ''}';
    if (_controller.text != next) {
      final offset = _controller.selection.baseOffset.clamp(0, next.length);
      _controller.value = TextEditingValue(
        text: next,
        selection: TextSelection.collapsed(offset: offset),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      controller: _controller,
      maxLines: widget.lines,
      keyboardType: widget.numeric ? TextInputType.number : null,
      decoration: InputDecoration(
        labelText: widget.label,
        errorText: widget.label.toLowerCase().contains('url')
            ? modernMediaIssue(widget.value)
            : null,
        border: const OutlineInputBorder(),
      ),
      onChanged: widget.onChanged,
    ),
  );
}

/// A structured recursive editor retains extensions and supports app documents
/// with lists, object maps and legacy row arrays without exposing JSON text.
class ModernContentEditor extends StatelessWidget {
  const ModernContentEditor({
    super.key,
    required this.value,
    required this.onChanged,
    this.name = 'Konten',
    this.depth = 0,
  });
  final dynamic value;
  final ValueChanged<dynamic> onChanged;
  final String name;
  final int depth;
  Future<void> _addKey(BuildContext context, Map<String, dynamic> map) async {
    final controller = TextEditingController();
    String kind = 'text';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(
            ['conversations', 'secondary_conversations'].contains(name)
                ? 'Tambah kontak / grup'
                : 'Tambah bagian',
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: controller,
                decoration: const InputDecoration(
                  labelText: 'Nama bagian / ID kontak',
                ),
              ),
              DropdownButton<String>(
                value: kind,
                items: const [
                  DropdownMenuItem(value: 'text', child: Text('Teks')),
                  DropdownMenuItem(value: 'list', child: Text('Daftar')),
                  DropdownMenuItem(value: 'object', child: Text('Rincian')),
                ],
                onChanged: (v) => set(() => kind = v!),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Tambah'),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true && controller.text.trim().isNotEmpty) {
      final copy = {...map};
      final key = controller.text.trim();
      if (!copy.containsKey(key)) {
        copy[key] = name == 'conversations' || kind == 'list'
            ? <dynamic>[]
            : kind == 'object'
            ? <String, dynamic>{}
            : '';
      }
      onChanged(copy);
    }
    controller.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label = _labels[name] ?? name;
    if (value is Map) {
      final map = modernMap(value);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final entry in map.entries)
            if (entry.key != 'format_version')
              ModernContentEditor(
                key: ValueKey('$name.${entry.key}'),
                name: entry.key,
                value: entry.value,
                depth: depth + 1,
                onChanged: (v) => onChanged({...map, entry.key: v}),
              ),
          TextButton.icon(
            onPressed: () => _addKey(context, map),
            icon: const Icon(Icons.add),
            label: Text(
              name == 'conversations'
                  ? 'Tambah kontak / grup'
                  : 'Tambah bagian',
            ),
          ),
        ],
      );
    }
    if (value is List) {
      final list = modernList(value);
      if ((name == 'lines' || name == 'after') &&
          list.every((row) => row is List && row.length >= 2)) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(label),
            for (var i = 0; i < list.length; i++)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      ModernField(
                        label: 'Pengirim',
                        value: list[i][0],
                        onChanged: (v) {
                          final copy = [...list];
                          final row = [...modernList(list[i])];
                          row[0] = v;
                          copy[i] = row;
                          onChanged(copy);
                        },
                      ),
                      ModernField(
                        label: 'Pesan',
                        value: list[i][1],
                        lines: 3,
                        onChanged: (v) {
                          final copy = [...list];
                          final row = [...modernList(list[i])];
                          row[1] = v;
                          copy[i] = row;
                          onChanged(copy);
                        },
                      ),
                      TextButton(
                        onPressed: () {
                          final copy = [...list]..removeAt(i);
                          onChanged(copy);
                        },
                        child: const Text('Hapus baris'),
                      ),
                    ],
                  ),
                ),
              ),
            TextButton.icon(
              onPressed: () => onChanged([
                ...list,
                ['them', ''],
              ]),
              icon: const Icon(Icons.add),
              label: const Text('Tambah pesan penutup'),
            ),
          ],
        );
      }

      final seedName =
          name == 'conversations' ||
              list.any((item) => item is Map && item.containsKey('sender'))
          ? 'messages'
          : name;
      void insert(int index) {
        final copy = [...list]..insert(index, modernItemSeed(seedName));
        onChanged(copy);
      }

      return ExpansionTile(
        initiallyExpanded: depth < 2,
        title: Text('$label (${list.length})'),
        children: [
          for (var i = 0; i < list.length; i++)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text('$label ${i + 1}')),
                        IconButton(
                          tooltip: 'Naik',
                          onPressed: i == 0
                              ? null
                              : () {
                                  final copy = [...list];
                                  final item = copy.removeAt(i);
                                  copy.insert(i - 1, item);
                                  onChanged(copy);
                                },
                          icon: const Icon(Icons.arrow_upward),
                        ),
                        IconButton(
                          tooltip: 'Turun',
                          onPressed: i == list.length - 1
                              ? null
                              : () {
                                  final copy = [...list];
                                  final item = copy.removeAt(i);
                                  copy.insert(i + 1, item);
                                  onChanged(copy);
                                },
                          icon: const Icon(Icons.arrow_downward),
                        ),
                        IconButton(
                          tooltip: 'Sisipkan di bawah',
                          onPressed: () => insert(i + 1),
                          icon: const Icon(Icons.playlist_add),
                        ),
                        IconButton(
                          tooltip: 'Hapus item',
                          onPressed: () {
                            final copy = [...list]..removeAt(i);
                            onChanged(copy);
                          },
                          icon: const Icon(Icons.delete_outline),
                        ),
                      ],
                    ),
                    CallbackShortcuts(
                      bindings:
                          seedName == 'messages' || seedName == 'responses'
                          ? {
                              SingleActivator(LogicalKeyboardKey.enter): () =>
                                  insert(i + 1),
                            }
                          : {},
                      child: ModernContentEditor(
                        key: ValueKey('$name.$i.${list.length}'),
                        value: list[i],
                        name: name == 'conversations' ? 'messages' : name,
                        depth: depth + 1,
                        onChanged: (v) {
                          final copy = [...list];
                          copy[i] = v;
                          onChanged(copy);
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          TextButton.icon(
            onPressed: () => onChanged([...list, modernItemSeed(seedName)]),
            icon: const Icon(Icons.add),
            label: Text('Tambah $label'),
          ),
        ],
      );
    }
    if (value is bool) {
      return SwitchListTile(
        title: Text(label),
        value: value as bool,
        onChanged: onChanged,
      );
    }
    if (name == 'id') {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: SelectableText(
          'ID: ${value ?? ''}',
          style: Theme.of(context).textTheme.labelSmall,
        ),
      );
    }
    const options = <String, List<String>>{
      'sender': ['me', 'them'],
      'role': ['owner', 'companion', 'person', 'group'],
      'presentation': ['message', 'note', 'instagram'],
      'direction': ['receive', 'send'],
      'app': ['whatsapp', 'line', 'kakao', 'imessage'],
    };
    if (options.containsKey(name)) {
      final choices = {
        ...options[name]!,
        if (value is String && (value as String).isNotEmpty) value as String,
      };
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: DropdownButtonFormField<String>(
          key: ValueKey('$name.$value'),
          isExpanded: true,
          initialValue: choices.contains(value)
              ? value as String
              : choices.first,
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
          ),
          items: choices
              .map(
                (v) => DropdownMenuItem(
                  value: v,
                  child: Text(
                    v == 'me'
                        ? 'Pemilik HP'
                        : v == 'them'
                        ? 'Kontak adegan'
                        : v,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
              .toList(),
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      );
    }
    final isMedia = [
      'avatar',
      'image_url',
      'media_url',
      'photo',
      'wallpaper_url',
    ].contains(name);
    final isAudio = name == 'audio_url';
    final isVideo = ['video_url', 'video_asset'].contains(name);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: ModernField(
            label: isVideo ? '$label (tautan video)' : label,
            value: value,
            lines:
                [
                  'text',
                  'body',
                  'bio',
                  'caption',
                  'summary',
                  'description',
                ].contains(name)
                ? 3
                : 1,
            numeric: value is num,
            onChanged: (v) =>
                onChanged(value is num ? num.tryParse(v) ?? 0 : v),
          ),
        ),
        if (isMedia || isAudio)
          IconButton(
            tooltip: isAudio ? 'Unggah audio' : 'Unggah gambar',
            icon: const Icon(Icons.upload),
            onPressed: () async {
              File? file;
              if (isAudio) {
                final picked = await FilePicker.platform.pickFiles(
                  type: FileType.custom,
                  allowedExtensions: ['mp3', 'm4a', 'wav', 'ogg'],
                );
                final path = picked?.files.single.path;
                if (path != null) file = File(path);
              } else {
                file = await ImageService.pickForUpload();
              }
              if (file == null) return;
              final res = await ApiService.uploadMedia(file);
              if (!res.success) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        modernAuthorError(res, action: 'mengunggah media'),
                      ),
                    ),
                  );
                }
                return;
              }
              final data = modernMap(res.payload);
              final url =
                  data['public_url'] ??
                  data['url'] ??
                  modernMap(data['media'])['public_url'];
              if (url != null) onChanged(url);
            },
          ),
      ],
    );
  }
}

class ModernFlowComposer extends StatefulWidget {
  const ModernFlowComposer({
    super.key,
    this.initialSceneId,
    required this.flow,
    required this.onChanged,
    required this.cast,
    this.onAiAssist,
  });
  final String? initialSceneId;
  final Map<String, dynamic> flow;
  final ValueChanged<Map<String, dynamic>> onChanged;
  final List<Map<String, dynamic>> cast;
  final ValueChanged<String>? onAiAssist;
  @override
  State<ModernFlowComposer> createState() => _ModernFlowComposerState();
}

class _ModernFlowComposerState extends State<ModernFlowComposer> {
  int selected = 0;
  bool mapView = false;
  final TransformationController _mapTransform = TransformationController();
  @override
  void initState() {
    super.initState();
    final index = scenes.indexWhere(
      (scene) => scene['id'] == widget.initialSceneId,
    );
    if (index >= 0) selected = index;
  }

  @override
  void dispose() {
    _mapTransform.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get scenes =>
      modernList(widget.flow['scenes']).map(modernMap).toList();
  void patchScene(int index, Map<String, dynamic> patch) {
    final list = scenes;
    list[index] = {...list[index], ...patch};
    widget.onChanged({...widget.flow, 'scenes': list});
  }

  void addScene() {
    final list = scenes;
    final id = modernId('scene');
    if (list.isNotEmpty &&
        modernList(list.last['choices']).isEmpty &&
        '${list.last['next'] ?? ''}'.isEmpty &&
        list.last['type'] != 'ending') {
      list[list.length - 1] = {...list.last, 'next': id};
    }
    list.add({
      'id': id,
      'type': 'chat',
      'title': 'Adegan ${list.length + 1}',
      'contact': widget.cast.isEmpty ? '' : widget.cast.first['id'],
      'messages': <dynamic>[],
    });
    widget.onChanged({
      ...widget.flow,
      'start': modernFirstText([widget.flow['start']]).isEmpty
          ? list.first['id']
          : widget.flow['start'],
      'scenes': list,
    });
    setState(() => selected = list.length - 1);
  }

  void insertAfter(int index, {int? choiceIndex}) {
    final items = scenes;
    final source = items[index];
    final id = modernId('scene');
    String target;
    if (choiceIndex != null) {
      final choices = [...modernList(source['choices'])];
      final choice = modernMap(choices[choiceIndex]);
      target = '${choice['to'] ?? ''}';
      choices[choiceIndex] = {...choice, 'to': id};
      items[index] = {...source, 'choices': choices};
    } else {
      target = '${source['next'] ?? ''}';
      items[index] = {...source, 'next': id};
    }
    items.insert(index + 1, {
      'id': id,
      'title': 'Adegan ${items.length + 1}',
      'type': 'chat',
      'contact': source['contact'],
      'messages': <dynamic>[],
      'next': target,
    });
    widget.onChanged({...widget.flow, 'scenes': items});
    setState(() {
      selected = index + 1;
      mapView = false;
    });
  }

  void moveLinear(int index, int delta) {
    final items = scenes;
    final target = index + delta;
    if (target < 0 || target >= items.length) return;
    final moved = items.removeAt(index);
    items.insert(target, moved);
    for (var i = 0; i < items.length; i++) {
      items[i] = {
        ...items[i],
        'next': i + 1 < items.length ? items[i + 1]['id'] : '',
      };
    }
    widget.onChanged({
      ...widget.flow,
      'start': items.first['id'],
      'scenes': items,
    });
    setState(() => selected = target);
  }

  Widget _graph() {
    final items = scenes;
    return Column(
      children: [
        Wrap(
          spacing: 4,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            IconButton(
              tooltip: 'Perkecil peta',
              onPressed: () =>
                  _mapTransform.value = _mapTransform.value.clone()
                    ..scaleByDouble(0.8, 0.8, 1, 1),
              icon: const Icon(Icons.zoom_out),
            ),
            IconButton(
              tooltip: 'Perbesar peta',
              onPressed: () =>
                  _mapTransform.value = _mapTransform.value.clone()
                    ..scaleByDouble(1.25, 1.25, 1, 1),
              icon: const Icon(Icons.zoom_in),
            ),
            TextButton(
              onPressed: () => _mapTransform.value = Matrix4.identity(),
              child: const Text('Sesuaikan peta'),
            ),
          ],
        ),
        SizedBox(
          height: 460,
          child: InteractiveViewer(
            transformationController: _mapTransform,
            constrained: false,
            minScale: 0.3,
            maxScale: 2.5,
            boundaryMargin: const EdgeInsets.all(120),
            child: SizedBox(
              width: 560,
              child: Column(
                children: [
                  for (var i = 0; i < items.length; i++)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${items[i]['title'] ?? items[i]['id']}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () => setState(() {
                                    selected = i;
                                    mapView = false;
                                  }),
                                  child: const Text('Edit adegan'),
                                ),
                              ],
                            ),
                            Text('${items[i]['type']}'),
                            if (modernList(items[i]['choices']).isEmpty)
                              Text('Lanjut -> ${items[i]['next'] ?? 'Selesai'}')
                            else
                              for (final raw in modernList(items[i]['choices']))
                                Text(
                                  '${modernMap(raw)['text']} -> ${modernMap(raw)['to']}',
                                ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget destination(
    String label,
    dynamic value,
    ValueChanged<String> onChanged, {
    bool allowEnd = true,
  }) {
    final options = <String, String>{
      if (allowEnd) '': 'Selesai',
      for (final s in scenes) '${s['id']}': '${s['title'] ?? s['id']}',
      for (final e in modernMap(widget.flow['endings']).entries)
        e.key: 'Ending: ${modernMap(e.value)['title'] ?? e.key}',
    };
    if (value != null && !options.containsKey('$value')) {
      options['$value'] = 'Tujuan tidak ditemukan: $value';
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DropdownButtonFormField<String>(
        key: ValueKey('$label.$value.${options.length}'),
        initialValue: options.containsKey(value)
            ? value
            : options.keys.firstOrNull,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
        isExpanded: true,
        items: options.entries
            .map(
              (e) => DropdownMenuItem(
                value: e.key,
                child: Text(e.value, overflow: TextOverflow.ellipsis),
              ),
            )
            .toList(),
        onChanged: (v) {
          if (v != null) onChanged(v);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = scenes;
    if (selected >= list.length) selected = (list.length - 1).clamp(0, 1 << 30);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final seg = SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(
                        value: false,
                        label: Text(
                          'Adegan',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      ButtonSegment(
                        value: true,
                        label: Text(
                          'Peta alur',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                    selected: {mapView},
                    onSelectionChanged: (v) => setState(() => mapView = v.first),
                  );
                  if (constraints.maxWidth < 320 ||
                      MediaQuery.textScalerOf(context).scale(14) > 20) {
                    return SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: seg,
                    );
                  }
                  return seg;
                },
              ),
            ),
            IconButton(
              key: const Key('modern_add_scene'),
              tooltip: 'Tambah adegan',
              onPressed: addScene,
              icon: const Icon(Icons.add_circle_outline),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (list.isNotEmpty)
          destination(
            'Adegan pembuka',
            widget.flow['start'],
            (v) => widget.onChanged({...widget.flow, 'start': v}),
            allowEnd: false,
          ),
        if (mapView) _graph(),
        if (!mapView) ...[
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (var i = 0; i < list.length; i++)
                ChoiceChip(
                  label: Text(
                    () {
                      final title = '${list[i]['title'] ?? ''}'.trim();
                      final base = '${i + 1}. ${title.isEmpty ? 'Adegan' : title}';
                      final summary = _sceneChipSummary(list[i]);
                      return summary.isEmpty ? base : '$base · $summary';
                    }(),
                  ),
                  selected: selected == i,
                  onSelected: (_) => setState(() => selected = i),
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (list.isEmpty)
            const Text(
              'Tambah adegan pertama, lalu tulis pesan dan tujuan ceritanya.',
            ),
          if (list.isNotEmpty) _scene(list[selected], selected),
        ],
        const SizedBox(height: 24),
        _endings(),
      ],
    );
  }

  Widget _scene(Map<String, dynamic> scene, int index) {
    final type = '${scene['type'] ?? 'chat'}';
    return Column(
      key: ValueKey(scene['id']),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.onAiAssist != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => widget.onAiAssist!('${scene['id']}'),
              icon: const Icon(Icons.psychology_outlined),
              label: const Text('Poles adegan ini dengan AI'),
            ),
          ),
        Row(
          children: [
            TextButton.icon(
              onPressed: () => setState(() => mapView = true),
              icon: const Icon(Icons.account_tree_outlined),
              label: const Text('Kembali ke peta'),
            ),
            const Spacer(),
            if (!scenes.any((s) => modernList(s['choices']).isNotEmpty)) ...[
              IconButton(
                tooltip: 'Naikkan adegan',
                onPressed: index > 0 ? () => moveLinear(index, -1) : null,
                icon: const Icon(Icons.arrow_upward),
              ),
              IconButton(
                tooltip: 'Turunkan adegan',
                onPressed: index < scenes.length - 1
                    ? () => moveLinear(index, 1)
                    : null,
                icon: const Icon(Icons.arrow_downward),
              ),
            ],
          ],
        ),
        ModernField(
          label: 'Judul adegan',
          value: scene['title'],
          onChanged: (v) => patchScene(index, {'title': v}),
        ),
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: modernSceneNames.containsKey(type) ? type : null,
          decoration: const InputDecoration(labelText: 'Jenis adegan'),
          items: modernSceneNames.entries
              .map(
                (e) => DropdownMenuItem(
                  value: e.key,
                  child: Text(
                    e.value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
              .toList(),
          onChanged: (v) => patchScene(index, {'type': v}),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          key: ValueKey('contact.${scene['contact']}'),
          isExpanded: true,
          initialValue: widget.cast.any((c) => c['id'] == scene['contact'])
              ? scene['contact']
              : null,
          decoration: const InputDecoration(labelText: 'Kontak'),
          items: widget.cast
              .map(
                (c) => DropdownMenuItem<String>(
                  value: '${c['id']}',
                  child: Text(
                    '${c['name'] ?? c['id']}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
              .toList(),
          onChanged: (v) => patchScene(index, {'contact': v}),
        ),
        const SizedBox(height: 12),
        ModernField(
          label: 'Aplikasi (kosong: utama)',
          value: scene['app'],
          onChanged: (v) => patchScene(index, {'app': v}),
        ),
        ModernContentEditor(
          value: modernList(scene['messages']),
          name: 'messages',
          onChanged: (v) => patchScene(index, {'messages': v}),
        ),
        if (scene.containsKey('text') || !['chat', 'choice'].contains(type))
          ModernField(
            label: 'Isi adegan',
            value: scene['text'],
            lines: 3,
            onChanged: (v) => patchScene(index, {'text': v}),
          ),
        if (['photo', 'image', 'send_photo'].contains(type))
          ModernContentEditor(
            value: scene['photo'] ?? '',
            name: 'photo',
            onChanged: (v) => patchScene(index, {'photo': v}),
          ),
        if (type == 'note_unlock') ...[
          ModernField(
            label: 'ID catatan yang dibuka',
            value: scene['note_id'],
            onChanged: (v) => patchScene(index, {'note_id': v}),
          ),
          ModernField(
            label: 'Kata pembuka catatan (berbeda dari PIN ponsel)',
            value: scene['passcode'] ?? scene['unlock_code'],
            onChanged: (v) => patchScene(index, {'unlock_code': v}),
          ),
          ModernField(
            label: 'Isi catatan setelah terbuka (opsional)',
            value: scene['note_text'],
            lines: 3,
            onChanged: (v) => patchScene(index, {'note_text': v}),
          ),
        ],
        if (['call', 'facetime'].contains(type))
          ModernContentEditor(
            value: scene['audio_url'] ?? '',
            name: 'audio_url',
            onChanged: (v) => patchScene(index, {'audio_url': v}),
          ),
        if (['facetime', 'youtube'].contains(type))
          ModernContentEditor(
            name: 'video_url',
            value: scene['video_url'] ?? '',
            onChanged: (v) => patchScene(index, {'video_url': v}),
          ),
        if (['call', 'facetime'].contains(type))
          ModernField(
            label: 'Pesan saat panggilan ditolak',
            value: scene['declined_text'],
            onChanged: (v) => patchScene(index, {'declined_text': v}),
          ),
        if (type == 'mail')
          ModernContentEditor(
            name: 'Email',
            value: modernMap(scene['mail']).isEmpty
                ? {
                    'from': '',
                    'to': '',
                    'subject': '',
                    'body': '',
                    'direction': 'receive',
                    'attachments': <dynamic>[],
                  }
                : scene['mail'],
            onChanged: (v) => patchScene(index, {'mail': v}),
          ),
        if ([
          'write_note',
          'open_instagram',
          'post_on_x',
          'ending',
        ].contains(type))
          ModernField(
            label: 'ID konten tujuan',
            value: scene['target'],
            onChanged: (v) => patchScene(index, {'target': v}),
          ),
        ModernContentEditor(
          name: 'Suasana',
          value: modernMap(scene['atmosphere']).isEmpty
              ? {'transition_text': '', 'sound_effect': ''}
              : scene['atmosphere'],
          onChanged: (v) => patchScene(index, {'atmosphere': v}),
        ),
        if (['choice', 'reply_choices'].contains(type)) ...[
          _choices(scene, index),
          TextButton.icon(
            onPressed: () => patchScene(index, {
              'choices': [
                ...modernList(scene['choices']),
                {'text': '', 'to': '', 'point': 0, 'responses': <dynamic>[]},
              ],
            }),
            icon: const Icon(Icons.add),
            label: const Text('Tambah pilihan'),
          ),
        ] else
          destination(
            'Adegan berikutnya',
            scene['next'] ?? '',
            (v) => patchScene(index, {'next': v}),
          ),
        if (!['choice', 'reply_choices'].contains(type))
          TextButton.icon(
            onPressed: () => insertAfter(index),
            icon: const Icon(Icons.playlist_add),
            label: const Text('Sisipkan adegan setelah ini'),
          ),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            TextButton.icon(
              onPressed: () {
                final copy = modernCopy(scene)..['id'] = modernId('scene');
                final items = scenes..insert(index + 1, copy);
                widget.onChanged({...widget.flow, 'scenes': items});
                setState(() => selected = index + 1);
              },
              icon: const Icon(Icons.copy),
              label: const Text('Duplikat'),
            ),
            TextButton.icon(
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Hapus adegan ini?'),
                    content: const Text(
                      'Tujuan dari adegan lain harus diperbarui sebelum diterbitkan.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Batal'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Hapus'),
                      ),
                    ],
                  ),
                );
                if (ok == true) {
                  final items = scenes..removeAt(index);
                  widget.onChanged({...widget.flow, 'scenes': items});
                }
              },
              icon: const Icon(Icons.delete_outline),
              label: const Text('Hapus'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _choices(Map<String, dynamic> scene, int index) {
    final choices = modernList(scene['choices']);
    return Column(
      children: [
        for (var c = 0; c < choices.length; c++)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Builder(
                builder: (context) {
                  final ch = modernMap(choices[c]);
                  void change(Map<String, dynamic> patch) {
                    final items = [...choices];
                    items[c] = {...ch, ...patch};
                    patchScene(index, {'choices': items});
                  }

                  return Column(
                    children: [
                      ModernField(
                        label: 'Balasan pilihan ${c + 1}',
                        value: ch['text'],
                        onChanged: (v) => change({'text': v}),
                      ),
                      destination(
                        'Tujuan pilihan ${c + 1}',
                        ch['to'] ?? '',
                        (v) => change({'to': v}),
                        allowEnd: false,
                      ),
                      TextButton.icon(
                        onPressed: () => insertAfter(index, choiceIndex: c),
                        icon: const Icon(Icons.playlist_add),
                        label: const Text('Tambah adegan setelah balasan ini'),
                      ),
                      ModernField(
                        label: 'Pengaruh ending',
                        value: ch['point'] ?? 0,
                        numeric: true,
                        onChanged: (v) =>
                            change({'point': int.tryParse(v) ?? 0}),
                      ),
                      ModernField(
                        label: 'Jeda balasan (milidetik)',
                        value: ch['delay_ms'] ?? 0,
                        numeric: true,
                        onChanged: (v) =>
                            change({'delay_ms': int.tryParse(v) ?? 0}),
                      ),
                      ModernContentEditor(
                        name: 'responses',
                        value: modernList(ch['responses']),
                        onChanged: (v) => change({'responses': v}),
                      ),
                      TextButton(
                        onPressed: () {
                          final items = [...choices]..removeAt(c);
                          patchScene(index, {'choices': items});
                        },
                        child: const Text('Hapus pilihan'),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
      ],
    );
  }

  Widget _endings() {
    final endings = modernMap(widget.flow['endings']);
    return ExpansionTile(
      title: const Text('Ending cerita'),
      initiallyExpanded: endings.isNotEmpty,
      children: [
        SwitchListTile(
          title: const Text('Satu ending'),
          value: widget.flow['single_ending'] != false,
          onChanged: (v) =>
              widget.onChanged({...widget.flow, 'single_ending': v}),
        ),
        ModernField(
          label: 'Ambang pengaruh ending',
          value: widget.flow['ending_threshold'] ?? 0,
          numeric: true,
          onChanged: (v) => widget.onChanged({
            ...widget.flow,
            'ending_threshold': int.tryParse(v) ?? 0,
          }),
        ),
        for (final entry in endings.entries)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: ModernContentEditor(
                key: ValueKey(entry.key),
                name: entry.key,
                value: entry.value,
                onChanged: (v) => widget.onChanged({
                  ...widget.flow,
                  'endings': {...endings, entry.key: v},
                }),
              ),
            ),
          ),
        TextButton.icon(
          onPressed: () {
            final id = modernId('ending');
            widget.onChanged({
              ...widget.flow,
              'endings': {
                ...endings,
                id: {
                  'title': 'Ending ${endings.length + 1}',
                  'summary': '',
                  'presentation': 'message',
                  'target': '',
                  'min_points': 0,
                  'lines': <dynamic>[],
                },
              },
            });
          },
          icon: const Icon(Icons.add),
          label: const Text('Tambah ending'),
        ),
      ],
    );
  }
}
