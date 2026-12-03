import 'package:flutter/material.dart';

import 'package:au_reader/core/services/image_service.dart';
import 'classic_fase6_logic.dart';
import 'classic_studio_logic.dart';

class ClassicPostEditorPanel extends StatefulWidget {
  const ClassicPostEditorPanel({
    super.key,
    required this.panelUid,
    required this.panel,
    required this.cast,
    required this.onPatchDoc,
  });

  final String panelUid;
  final Map<String, dynamic> panel;
  final List<ClassicCastMember> cast;
  final void Function(Map<String, dynamic> patch) onPatchDoc;

  @override
  State<ClassicPostEditorPanel> createState() => _ClassicPostEditorPanelState();
}

class _ClassicPostEditorPanelState extends State<ClassicPostEditorPanel> {
  late TextEditingController _bodyCtrl;
  late TextEditingController _metaCtrl;
  late TextEditingController _timeCtrl;
  late TextEditingController _dateCtrl;
  late TextEditingController _likesCtrl;
  late TextEditingController _commentsCtrl;
  late TextEditingController _repostsCtrl;
  late TextEditingController _viewsCtrl;
  late TextEditingController _quoteBodyCtrl;
  late TextEditingController _replyCtrl;
  String _replyAuthorKey = 'c_lead';
  bool _uploadingFeedImg = false;

  Map<String, dynamic> get _doc =>
      (widget.panel['doc_json'] as Map?)?.cast<String, dynamic>() ?? const {};

  @override
  void initState() {
    super.initState();
    _bodyCtrl = TextEditingController();
    _metaCtrl = TextEditingController();
    _timeCtrl = TextEditingController();
    _dateCtrl = TextEditingController();
    _likesCtrl = TextEditingController();
    _commentsCtrl = TextEditingController();
    _repostsCtrl = TextEditingController();
    _viewsCtrl = TextEditingController();
    _quoteBodyCtrl = TextEditingController();
    _replyCtrl = TextEditingController();
    _syncControllers();
  }

  @override
  void didUpdateWidget(covariant ClassicPostEditorPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.panelUid != widget.panelUid ||
        oldWidget.panel['skin'] != widget.panel['skin']) {
      _syncControllers();
    }
  }

  void _syncControllers() {
    final doc = _doc;
    _bodyCtrl.text = (doc['postText'] ?? doc['text'] ?? '').toString();
    final isTikTok = widget.panel['skin'] == 'tiktok_post';
    _metaCtrl.text = isTikTok
        ? (doc['musicTitle'] ?? '').toString()
        : (doc['location'] ?? '').toString();
    _timeCtrl.text = (doc['time'] ?? '21:15').toString();
    _dateCtrl.text = (doc['date'] ?? '').toString();
    final metrics = (doc['metrics'] as Map?)?.cast<String, dynamic>() ?? {};
    _likesCtrl.text = (metrics['likes'] ?? '12400').toString();
    _commentsCtrl.text = (metrics['comments'] ?? '42').toString();
    _repostsCtrl.text = (metrics['reposts'] ?? '3200').toString();
    _viewsCtrl.text = (metrics['views'] ?? '185000').toString();
    final quote = (doc['quotePost'] as Map?)?.cast<String, dynamic>() ?? {};
    _quoteBodyCtrl.text = (quote['body'] ?? '').toString();
    if (widget.cast.isNotEmpty &&
        !widget.cast.any((c) => c.charKey == _replyAuthorKey)) {
      _replyAuthorKey = widget.cast.last.charKey;
    }
  }

  @override
  void dispose() {
    _bodyCtrl.dispose();
    _metaCtrl.dispose();
    _timeCtrl.dispose();
    _dateCtrl.dispose();
    _likesCtrl.dispose();
    _commentsCtrl.dispose();
    _repostsCtrl.dispose();
    _viewsCtrl.dispose();
    _quoteBodyCtrl.dispose();
    _replyCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final doc = _doc;
    final skin = (widget.panel['skin'] ?? 'twitter').toString();
    if (skin == 'x_home') {
      return _buildXHomeEditor(doc);
    }
    final isTikTok = skin == 'tiktok_post';
    final metrics = (doc['metrics'] as Map?)?.cast<String, dynamic>() ?? {};
    final quote = (doc['quotePost'] as Map?)?.cast<String, dynamic>() ?? {};
    final quoteEnabled = quote['enabled'] == true;
    final replies = ((doc['replies'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => e.cast<String, dynamic>())
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _bodyCtrl,
          maxLines: 3,
          style: const TextStyle(color: Colors.white, fontSize: 13),
          decoration: const InputDecoration(
            labelText: 'Isi Postingan / Caption (#hashtag, @mention)',
            labelStyle: TextStyle(color: Colors.white70),
            border: OutlineInputBorder(),
          ),
          onChanged: (v) => widget.onPatchDoc({'postText': v}),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _timeCtrl,
                style: const TextStyle(color: Colors.white, fontSize: 12),
                decoration: const InputDecoration(
                  labelText: 'Waktu (mis. 21:15)',
                  labelStyle: TextStyle(color: Colors.white70),
                  border: OutlineInputBorder(),
                ),
                onChanged: (v) => widget.onPatchDoc({'time': v}),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _dateCtrl,
                style: const TextStyle(color: Colors.white, fontSize: 12),
                decoration: const InputDecoration(
                  labelText: 'Tanggal (mis. 16 Nov 2026)',
                  labelStyle: TextStyle(color: Colors.white70),
                  border: OutlineInputBorder(),
                ),
                onChanged: (v) => widget.onPatchDoc({'date': v}),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _metaCtrl,
          style: const TextStyle(color: Colors.white, fontSize: 12),
          decoration: InputDecoration(
            labelText: isTikTok ? 'Judul Audio / Musik' : 'Lokasi (IG / Opsional)',
            labelStyle: const TextStyle(color: Colors.white70),
            border: const OutlineInputBorder(),
          ),
          onChanged: (v) => widget.onPatchDoc(
            isTikTok ? {'musicTitle': v} : {'location': v},
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _likesCtrl,
                style: const TextStyle(color: Colors.white, fontSize: 12),
                decoration: const InputDecoration(
                  labelText: 'Likes',
                  labelStyle: TextStyle(color: Colors.white70),
                  border: OutlineInputBorder(),
                ),
                onChanged: (v) => widget.onPatchDoc({
                  'metrics': {...metrics, 'likes': v},
                }),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: TextField(
                controller: _commentsCtrl,
                style: const TextStyle(color: Colors.white, fontSize: 12),
                decoration: const InputDecoration(
                  labelText: 'Komentar',
                  labelStyle: TextStyle(color: Colors.white70),
                  border: OutlineInputBorder(),
                ),
                onChanged: (v) => widget.onPatchDoc({
                  'metrics': {...metrics, 'comments': v},
                }),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: TextField(
                controller: _repostsCtrl,
                style: const TextStyle(color: Colors.white, fontSize: 12),
                decoration: const InputDecoration(
                  labelText: 'Share',
                  labelStyle: TextStyle(color: Colors.white70),
                  border: OutlineInputBorder(),
                ),
                onChanged: (v) => widget.onPatchDoc({
                  'metrics': {...metrics, 'reposts': v},
                }),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: TextField(
                controller: _viewsCtrl,
                style: const TextStyle(color: Colors.white, fontSize: 12),
                decoration: const InputDecoration(
                  labelText: 'Views',
                  labelStyle: TextStyle(color: Colors.white70),
                  border: OutlineInputBorder(),
                ),
                onChanged: (v) => widget.onPatchDoc({
                  'metrics': {...metrics, 'views': v},
                }),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SwitchListTile.adaptive(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text(
            'Sematkan Quote Post',
            style: TextStyle(color: Colors.white, fontSize: 13),
          ),
          value: quoteEnabled,
          onChanged: (v) => widget.onPatchDoc({
            'quotePost': {
              'enabled': v,
              'authorId': (quote['authorId'] ??
                      (widget.cast.isNotEmpty ? widget.cast.last.charKey : 'c_lead'))
                  .toString(),
              'body': _quoteBodyCtrl.text.isEmpty
                  ? 'Bukannya tadi dia bilang masih di kantor?'
                  : _quoteBodyCtrl.text,
            },
          }),
        ),
        if (quoteEnabled) ...[
          if (widget.cast.isNotEmpty)
            DropdownButton<String>(
              isExpanded: true,
              value: widget.cast.any((c) => c.charKey == quote['authorId'])
                  ? quote['authorId'].toString()
                  : widget.cast.first.charKey,
              dropdownColor: const Color(0xFF1C202B),
              style: const TextStyle(color: Colors.white, fontSize: 12),
              items: widget.cast
                  .map((c) => DropdownMenuItem(
                        value: c.charKey,
                        child: Text('Quote: ${c.displayName}'),
                      ))
                  .toList(),
              onChanged: (v) {
                if (v != null) {
                  widget.onPatchDoc({
                    'quotePost': {...quote, 'enabled': true, 'authorId': v},
                  });
                }
              },
            ),
          TextField(
            controller: _quoteBodyCtrl,
            maxLines: 2,
            style: const TextStyle(color: Colors.white, fontSize: 12),
            decoration: const InputDecoration(
              labelText: 'Teks Quote Post',
              labelStyle: TextStyle(color: Colors.white70),
              border: OutlineInputBorder(),
            ),
            onChanged: (v) => widget.onPatchDoc({
              'quotePost': {...quote, 'enabled': true, 'body': v},
            }),
          ),
        ],
        const SizedBox(height: 10),
        Text(
          'Balasan Thread / Komentar (${replies.length}/20)',
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        for (final rep in replies)
          ListTile(
            dense: true,
            tileColor: Colors.white.withValues(alpha: 0.04),
            title: Text(
              (rep['text'] ?? '').toString(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 12),
            ),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline, size: 16, color: Colors.redAccent),
              onPressed: () {
                final filtered =
                    replies.where((r) => r['id'] != rep['id']).toList();
                widget.onPatchDoc({'replies': filtered});
              },
            ),
          ),
        const SizedBox(height: 6),
        Row(
          children: [
            if (widget.cast.isNotEmpty)
              DropdownButton<String>(
                value: widget.cast.any((c) => c.charKey == _replyAuthorKey)
                    ? _replyAuthorKey
                    : widget.cast.first.charKey,
                dropdownColor: const Color(0xFF1C202B),
                style: const TextStyle(color: Colors.white, fontSize: 12),
                items: widget.cast
                    .map((c) => DropdownMenuItem(
                          value: c.charKey,
                          child: Text(c.displayName),
                        ))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _replyAuthorKey = v);
                },
              ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _replyCtrl,
                style: const TextStyle(color: Colors.white, fontSize: 12),
                decoration: const InputDecoration(
                  hintText: 'Tulis balasan thread...',
                  hintStyle: TextStyle(color: Colors.white54),
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 6),
            IconButton.filled(
              icon: const Icon(Icons.add_comment_outlined, size: 18),
              onPressed: () {
                final t = _replyCtrl.text.trim();
                if (t.isEmpty) return;
                final updated = ClassicStudioLogic.upsertPostReply(doc, {
                  'id': ClassicStudioLogic.makeUid('rep'),
                  'authorId': _replyAuthorKey,
                  'text': t,
                  'time': '2m',
                  'likes': 24,
                });
                widget.onPatchDoc({'replies': updated['replies']});
                _replyCtrl.clear();
              },
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildXHomeEditor(Map<String, dynamic> doc) {
    final tab = (doc['tab'] ?? 'for_you').toString() == 'following'
        ? 'following'
        : 'for_you';
    final feedPosts = ((doc['feedPosts'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e.cast<String, dynamic>()))
        .take(ClassicStudioLogic.maxXHomeFeedPosts)
        .toList();

    InputDecoration dec(String label) => InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: Colors.white70, fontSize: 12),
      enabledBorder: const OutlineInputBorder(
        borderSide: BorderSide(color: Colors.white24),
      ),
      focusedBorder: const OutlineInputBorder(
        borderSide: BorderSide(color: Color(0xFFF59E0B)),
      ),
      isDense: true,
    );

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF141720),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 48,
            child: SegmentedButton<String>(
              key: const Key('x_home_tab_toggle'),
              segments: const [
                ButtonSegment(value: 'for_you', label: Text('For you')),
                ButtonSegment(value: 'following', label: Text('Following')),
              ],
              selected: {tab},
              onSelectionChanged: (sel) {
                if (sel.isNotEmpty) widget.onPatchDoc({'tab': sel.first});
              },
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Postingan Timeline (${feedPosts.length}/${ClassicStudioLogic.maxXHomeFeedPosts})',
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFFFCD34D),
                  minimumSize: const Size(0, 48),
                ),
                onPressed: feedPosts.length >= ClassicStudioLogic.maxXHomeFeedPosts
                    ? null
                    : () {
                        final c = widget.cast.isNotEmpty ? widget.cast.first : null;
                        final next = [
                          ...feedPosts,
                          {
                            'id': ClassicStudioLogic.makeUid('xfp'),
                            'authorId': c?.charKey ?? '',
                            'authorName': c?.displayName ?? 'Tokoh Baru',
                            'authorHandle': c != null && c.handle.isNotEmpty
                                ? c.handle.replaceFirst(RegExp(r'^@'), '')
                                : 'tokohbaru',
                            'avatarUrl': c?.avatarUrl ?? '',
                            'verifiedTier': c?.verifiedTier ?? 'none',
                            'time': '5m',
                            'text': 'Ada update baru dari malam ini.',
                            'imageUrl': '',
                            'replies': '4',
                            'reposts': '12',
                            'likes': '89',
                            'views': '1.2K',
                          },
                        ];
                        widget.onPatchDoc({'feedPosts': next});
                      },
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text('Tambah Post'),
              ),
            ],
          ),
          for (var i = 0; i < feedPosts.length; i++) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF1A1E2A),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Post #${i + 1}',
                          style: const TextStyle(
                            color: Color(0xFFFCD34D),
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (feedPosts.length > 1)
                        IconButton(
                          constraints: const BoxConstraints(
                            minWidth: 48,
                            minHeight: 48,
                          ),
                          onPressed: () {
                            final next = [...feedPosts]..removeAt(i);
                            widget.onPatchDoc({'feedPosts': next});
                          },
                          icon: const Icon(
                            Icons.delete_outline,
                            size: 18,
                            color: Color(0xFFF87171),
                          ),
                        ),
                    ],
                  ),
                  if (widget.cast.isNotEmpty) ...[
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final c in widget.cast)
                          ActionChip(
                            label: Text(c.displayName),
                            onPressed: () {
                              final next = [...feedPosts];
                              next[i] = {
                                ...next[i],
                                'authorId': c.charKey,
                                'authorName': c.displayName,
                                'authorHandle': c.handle.isNotEmpty
                                    ? c.handle.replaceFirst(RegExp(r'^@'), '')
                                    : c.charKey,
                                'avatarUrl': ClassicFase6Logic.sanitizeMediaUrl(
                                  c.avatarUrl,
                                ),
                                'verifiedTier': c.verifiedTier,
                              };
                              widget.onPatchDoc({'feedPosts': next});
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextFormField(
                          key: ValueKey(
                            '${widget.panelUid}_xfp_name_${feedPosts[i]['id']}_${feedPosts[i]['authorId']}',
                          ),
                          initialValue: (feedPosts[i]['authorName'] ?? '').toString(),
                          style: const TextStyle(color: Colors.white, fontSize: 12.5),
                          decoration: dec('Nama'),
                          onChanged: (v) {
                            final next = [...feedPosts];
                            next[i] = {...next[i], 'authorName': v};
                            widget.onPatchDoc({'feedPosts': next});
                          },
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        flex: 2,
                        child: TextFormField(
                          key: ValueKey(
                            '${widget.panelUid}_xfp_handle_${feedPosts[i]['id']}_${feedPosts[i]['authorId']}',
                          ),
                          initialValue: (feedPosts[i]['authorHandle'] ?? '').toString(),
                          style: const TextStyle(color: Colors.white, fontSize: 12.5),
                          decoration: dec('Handle'),
                          onChanged: (v) {
                            final next = [...feedPosts];
                            next[i] = {...next[i], 'authorHandle': v};
                            widget.onPatchDoc({'feedPosts': next});
                          },
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextFormField(
                          key: ValueKey('${widget.panelUid}_xfp_time_${feedPosts[i]['id']}'),
                          initialValue: (feedPosts[i]['time'] ?? '12m').toString(),
                          style: const TextStyle(color: Colors.white, fontSize: 12.5),
                          decoration: dec('Waktu'),
                          onChanged: (v) {
                            final next = [...feedPosts];
                            next[i] = {...next[i], 'time': v};
                            widget.onPatchDoc({'feedPosts': next});
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    key: ValueKey('${widget.panelUid}_xfp_text_${feedPosts[i]['id']}'),
                    initialValue: (feedPosts[i]['text'] ?? '').toString(),
                    maxLines: 2,
                    style: const TextStyle(color: Colors.white, fontSize: 12.5),
                    decoration: dec('Isi Tweet'),
                    onChanged: (v) {
                      final next = [...feedPosts];
                      next[i] = {...next[i], 'text': v};
                      widget.onPatchDoc({'feedPosts': next});
                    },
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 48),
                        ),
                        onPressed: _uploadingFeedImg
                            ? null
                            : () async {
                                setState(() => _uploadingFeedImg = true);
                                try {
                                  final url =
                                      await ImageService.pickAndUploadToR2();
                                  if (url != null && url.isNotEmpty && mounted) {
                                    final next = [...feedPosts];
                                    next[i] = {
                                      ...next[i],
                                      'imageUrl':
                                          ClassicFase6Logic.sanitizeMediaUrl(url),
                                    };
                                    widget.onPatchDoc({'feedPosts': next});
                                  }
                                } finally {
                                  if (mounted) {
                                    setState(() => _uploadingFeedImg = false);
                                  }
                                }
                              },
                        icon: const Icon(Icons.image_outlined, size: 16),
                        label: Text(
                          (feedPosts[i]['imageUrl'] ?? '').toString().isNotEmpty
                              ? 'Ganti Foto'
                              : 'Tambah Foto',
                        ),
                      ),
                      if ((feedPosts[i]['imageUrl'] ?? '').toString().isNotEmpty)
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: const Color(0xFFF87171),
                            minimumSize: const Size(0, 48),
                          ),
                          onPressed: () {
                            final next = [...feedPosts];
                            next[i] = {...next[i], 'imageUrl': ''};
                            widget.onPatchDoc({'feedPosts': next});
                          },
                          icon: const Icon(Icons.delete_outline, size: 16),
                          label: const Text('Hapus Foto'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

