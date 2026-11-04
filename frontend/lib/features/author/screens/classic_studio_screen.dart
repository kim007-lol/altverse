import 'dart:convert';
import 'package:flutter/material.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/image_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/user_message.dart';
import '../../../core/widgets/pop_panel.dart';
import '../../reader/widgets/modern_phone_player.dart';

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
  final List<Map<String, dynamic>> _blocks = [];
  final List<Map<String, dynamic>> _characters = [];
  bool _isSaving = false;
  bool _isPreviewMode = false;

  @override
  void initState() {
    super.initState();
    _initData();
  }

  void _initData() {
    final chars = parseJsonList(widget.initialCharacters);
    for (final c in chars) {
      if (c is Map) _characters.add(Map<String, dynamic>.from(c));
    }
    if (_characters.isEmpty) {
      _characters.addAll([
        {'name': 'Ares', 'handle': 'ares_pratama'},
        {'name': 'Laras', 'handle': 'larasati_'},
      ]);
    }

    final rawList = parseJsonList(widget.initialAuScript);
    if (rawList.isNotEmpty) {
      for (final b in rawList) {
        if (b is Map) _blocks.add(Map<String, dynamic>.from(b));
      }
    } else {
      final map = parseJsonMap(widget.initialAuScript);
      if (map['blocks'] is List) {
        for (final b in map['blocks'] as List) {
          if (b is Map) _blocks.add(Map<String, dynamic>.from(b));
        }
      }
    }
  }

  Future<void> _saveCharactersToSeries() async {
    try {
      await ApiService.put(
        ApiEndpoints.authorSeriesUpdate(widget.seriesId),
        body: {'characters': jsonEncode(_characters)},
      );
    } catch (_) {}
  }

  Future<bool> _saveScript({bool showToast = true}) async {
    setState(() => _isSaving = true);
    try {
      final res = await ApiService.patch(
        ApiEndpoints.authorEpisodeUpdate(widget.episodeId),
        body: {
          'au_script': jsonEncode({'blocks': _blocks}),
        },
      );
      if (res.success) {
        if (showToast && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Draft kanvas AU Klasik berhasil disimpan'),
              backgroundColor: Colors.green,
            ),
          );
        }
        return true;
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(userMessage(res))),
          );
        }
        return false;
      }
    } catch (_) {
      return false;
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _publishEpisode() async {
    final saved = await _saveScript(showToast: false);
    if (!saved) return;
    setState(() => _isSaving = true);
    try {
      final res = await ApiService.post(
        ApiEndpoints.authorEpisodePublish(widget.episodeId),
        body: {},
      );
      if (res.success && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Episode AU Klasik berhasil dipublish!'),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context, true);
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(userMessage(res))),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _openCharacterBankSheet(AppThemeTokens tokens) {
    final nameCtrl = TextEditingController();
    final handleCtrl = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: tokens.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const PopSectionTitle(
                title: 'Bank Karakter Series',
                subtitle: 'Karakter dipakai ulang di seluruh chat dan tweet',
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (int i = 0; i < _characters.length; i++)
                    Chip(
                      label: Text(
                        '${_characters[i]['name']} (@${_characters[i]['handle']})',
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                      deleteIcon: const Icon(Icons.close, size: 16),
                      onDeleted: () {
                        setModal(() => _characters.removeAt(i));
                        setState(() {});
                        _saveCharactersToSeries();
                      },
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Nama Karakter',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: handleCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Username @handle',
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              PopButton(
                label: 'Tambah ke Bank Karakter',
                icon: Icons.person_add_alt_1_rounded,
                isPrimary: true,
                onPressed: () {
                  final n = nameCtrl.text.trim();
                  if (n.isEmpty) return;
                  final h = handleCtrl.text.trim().isEmpty
                      ? n.toLowerCase().replaceAll(' ', '_')
                      : handleCtrl.text.trim();
                  setModal(() {
                    _characters.add({'name': n, 'handle': h});
                    nameCtrl.clear();
                    handleCtrl.clear();
                  });
                  setState(() {});
                  _saveCharactersToSeries();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openAddBlockSheet(
    String type,
    AppThemeTokens tokens, {
    int? editIndex,
    Map<String, dynamic>? existing,
  }) {
    String selectedSender = (existing?['sender'] ?? '').toString().isNotEmpty
        ? existing!['sender'].toString()
        : (_characters.isNotEmpty
            ? (_characters.first['name'] ?? 'Karakter').toString()
            : 'Karakter');
    bool isRightSide = existing?['side'] == 'right';
    bool isDeleted = existing?['deleted'] == true;
    bool isVoiceNote = existing?['voice_note'] == true;
    final textCtrl = TextEditingController(
      text: (existing?['text'] ?? existing?['caption'] ?? '').toString(),
    );
    final extraCtrl = TextEditingController(
      text: (existing?['qrt_text'] ??
              existing?['banner'] ??
              existing?['image_url'] ??
              '')
          .toString(),
    );
    final timeCtrl = TextEditingController(
      text: (existing?['time'] ?? '21:15').toString(),
    );
    final isEditing = editIndex != null;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: tokens.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PopSectionTitle(
                title: isEditing
                    ? 'Edit Blok ${type.toUpperCase()}'
                    : type == 'chat'
                        ? 'Tambah Bubble Chat'
                        : type == 'tweet'
                            ? 'Tambah Postingan X / Tweet'
                            : type == 'narasi'
                                ? 'Tambah Paragraf Narasi'
                                : 'Tambah Gambar Inline',
                subtitle: 'Susun blok cerita tanpa perlu aplikasi edit luar',
              ),
              const SizedBox(height: 12),
              if (type == 'chat' || type == 'tweet') ...[
                Wrap(
                  spacing: 8,
                  children: _characters.map((c) {
                    final name = (c['name'] ?? '').toString();
                    final active = selectedSender == name;
                    return ChoiceChip(
                      label: Text(name),
                      selected: active,
                      onSelected: (_) =>
                          setModal(() => selectedSender = name),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
              ],
              if (type == 'chat') ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    FilterChip(
                      label: Text(isRightSide ? 'Posisi: Kanan (POV)' : 'Posisi: Kiri'),
                      selected: isRightSide,
                      onSelected: (v) => setModal(() => isRightSide = v),
                    ),
                    FilterChip(
                      label: const Text('Pesan Dihapus'),
                      selected: isDeleted,
                      onSelected: (v) => setModal(() => isDeleted = v),
                    ),
                    FilterChip(
                      label: const Text('Voice Note'),
                      selected: isVoiceNote,
                      onSelected: (v) => setModal(() => isVoiceNote = v),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
              ],
              if (type == 'narasi') ...[
                TextField(
                  controller: extraCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Banner Lokasi / Waktu (Opsional)',
                    hintText: 'mis. Stasiun Sudirman - 22:40 WIB',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
              ],
              if (type == 'image') ...[
                TextField(
                  controller: extraCtrl,
                  decoration: InputDecoration(
                    labelText: 'URL Gambar (Cloudflare R2)',
                    hintText: 'https://...',
                    isDense: true,
                    suffixIcon: IconButton(
                      tooltip: 'Unggah Foto ke Cloud R2',
                      icon: const Icon(Icons.cloud_upload_outlined, size: 20),
                      onPressed: () async {
                        final uploadedUrl =
                            await ImageService.pickAndUploadToR2();
                        if (uploadedUrl != null) {
                          setModal(() => extraCtrl.text = uploadedUrl);
                        }
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              TextField(
                controller: textCtrl,
                maxLines: type == 'narasi' ? 4 : 3,
                decoration: InputDecoration(
                  labelText: type == 'image'
                      ? 'Caption Gambar'
                      : isVoiceNote
                          ? 'Durasi Voice Note (mis. 0:24)'
                          : 'Isi Teks',
                  isDense: true,
                ),
              ),
              if (type == 'tweet') ...[
                const SizedBox(height: 10),
                TextField(
                  controller: extraCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Quote Retweet / QRT (Opsional)',
                    isDense: true,
                  ),
                ),
              ],
              if (type == 'chat') ...[
                const SizedBox(height: 10),
                TextField(
                  controller: timeCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Jam Pesan',
                    isDense: true,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              PopButton(
                label: isEditing ? 'Simpan Perubahan Blok' : 'Tambahkan ke Kanvas',
                icon: isEditing ? Icons.check_circle_outline : Icons.add_task_rounded,
                isPrimary: true,
                onPressed: () {
                  final block = <String, dynamic>{
                    'type': type,
                    'sender': selectedSender,
                    'text': textCtrl.text.trim(),
                  };
                  if (type == 'chat') {
                    block['side'] = isRightSide ? 'right' : 'left';
                    block['deleted'] = isDeleted;
                    block['voice_note'] = isVoiceNote;
                    block['time'] = timeCtrl.text.trim();
                  } else if (type == 'tweet') {
                    block['qrt_text'] = extraCtrl.text.trim();
                  } else if (type == 'narasi') {
                    block['banner'] = extraCtrl.text.trim();
                  } else if (type == 'image') {
                    block['image_url'] = extraCtrl.text.trim();
                    block['caption'] = textCtrl.text.trim();
                  }
                  setState(() {
                    if (isEditing) {
                      _blocks[editIndex] = block;
                    } else {
                      _blocks.add(block);
                    }
                  });
                  Navigator.pop(ctx);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);

    return Scaffold(
      backgroundColor: tokens.background,
      appBar: AppBar(
        backgroundColor: tokens.background,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Kanvas AU Klasik',
              style: TextStyle(
                fontFamily: tokens.displayFamily,
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: tokens.textPrimary,
              ),
            ),
            Text(
              widget.episodeTitle,
              style: TextStyle(fontSize: 11.5, color: tokens.textSecondary),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Bank Karakter',
            onPressed: () => _openCharacterBankSheet(tokens),
            icon: Icon(Icons.groups_rounded, color: tokens.accent),
          ),
          IconButton(
            tooltip: _isPreviewMode ? 'Mode Edit' : 'Pratinjau Pembaca',
            onPressed: () => setState(() => _isPreviewMode = !_isPreviewMode),
            icon: Icon(
              _isPreviewMode
                  ? Icons.edit_note_rounded
                  : Icons.visibility_rounded,
              color: tokens.textPrimary,
            ),
          ),
          IconButton(
            tooltip: 'Simpan Draft',
            onPressed: _isSaving ? null : () => _saveScript(),
            icon: Icon(Icons.save_outlined, color: tokens.textPrimary),
          ),
        ],
      ),
      body: Column(
        children: [
          // ─── Toolbar Tambah Blok ───
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: tokens.surface,
              border: Border(
                bottom: BorderSide(color: tokens.border, width: 1.5),
              ),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _toolButton(
                    label: '+ Chat WA',
                    icon: Icons.chat_bubble_outline_rounded,
                    tokens: tokens,
                    onTap: () => _openAddBlockSheet('chat', tokens),
                  ),
                  const SizedBox(width: 8),
                  _toolButton(
                    label: '+ Tweet X',
                    icon: Icons.alternate_email_rounded,
                    tokens: tokens,
                    onTap: () => _openAddBlockSheet('tweet', tokens),
                  ),
                  const SizedBox(width: 8),
                  _toolButton(
                    label: '+ Narasi',
                    icon: Icons.subject_rounded,
                    tokens: tokens,
                    onTap: () => _openAddBlockSheet('narasi', tokens),
                  ),
                  const SizedBox(width: 8),
                  _toolButton(
                    label: '+ Gambar',
                    icon: Icons.image_outlined,
                    tokens: tokens,
                    onTap: () => _openAddBlockSheet('image', tokens),
                  ),
                ],
              ),
            ),
          ),

          // ─── Area Kanvas / Pratinjau ───
          Expanded(
            child: _blocks.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: PopPanel(
                        padding: const EdgeInsets.all(24),
                        borderRadius: tokens.cardRadius,
                        shadowOffset: const Offset(3, 3),
                        backgroundColor: tokens.surface,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.forum_outlined,
                                size: 42, color: tokens.accent),
                            const SizedBox(height: 12),
                            Text(
                              'Kanvas AU Klasik Masih Kosong',
                              style: TextStyle(
                                fontFamily: tokens.displayFamily,
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: tokens.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Ketuk tombol + Chat WA, + Tweet X, atau + Narasi di atas untuk menyusun part cerita.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: tokens.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                : _isPreviewMode
                    ? ClassicAuBlockList(
                        blocks: _blocks,
                        characters: _characters,
                        tokens: tokens,
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: _blocks.length,
                        itemBuilder: (context, i) {
                          final b = _blocks[i];
                          final rawType = (b['type'] ?? 'chat').toString().toLowerCase();
                          final type = rawType.toUpperCase();
                          final sender = (b['sender'] ?? '').toString();
                          final text = (b['text'] ?? b['caption'] ?? '').toString();

                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: PopPanel(
                              onTap: () => _openAddBlockSheet(
                                rawType,
                                tokens,
                                editIndex: i,
                                existing: b,
                              ),
                              padding: const EdgeInsets.all(12),
                              borderRadius: tokens.cardRadius,
                              shadowOffset: const Offset(2, 2),
                              backgroundColor: tokens.surface,
                              child: Row(
                                children: [
                                  PopTag(
                                    label: type,
                                    isAccent: type == 'TWEET',
                                    fontSize: 9,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        if (sender.isNotEmpty && type != 'NARASI')
                                          Text(
                                            sender,
                                            style: TextStyle(
                                              fontFamily: tokens.displayFamily,
                                              fontWeight: FontWeight.w700,
                                              fontSize: 12,
                                              color: tokens.textPrimary,
                                            ),
                                          ),
                                        Text(
                                          text.isEmpty ? '(Blok media - ketuk untuk edit)' : text,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            color: tokens.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Edit Blok',
                                    icon: Icon(
                                      Icons.edit_outlined,
                                      size: 18,
                                      color: tokens.textSecondary,
                                    ),
                                    onPressed: () => _openAddBlockSheet(
                                      rawType,
                                      tokens,
                                      editIndex: i,
                                      existing: b,
                                    ),
                                  ),
                                  if (i > 0)
                                    IconButton(
                                      tooltip: 'Geser ke Atas',
                                      icon: const Icon(
                                          Icons.keyboard_arrow_up_rounded,
                                          size: 20),
                                      onPressed: () {
                                        setState(() {
                                          final item = _blocks.removeAt(i);
                                          _blocks.insert(i - 1, item);
                                        });
                                      },
                                    ),
                                  if (i < _blocks.length - 1)
                                    IconButton(
                                      tooltip: 'Geser ke Bawah',
                                      icon: const Icon(
                                          Icons.keyboard_arrow_down_rounded,
                                          size: 20),
                                      onPressed: () {
                                        setState(() {
                                          final item = _blocks.removeAt(i);
                                          _blocks.insert(i + 1, item);
                                        });
                                      },
                                    ),
                                  IconButton(
                                    tooltip: 'Hapus Blok',
                                    icon: const Icon(Icons.delete_outline,
                                        size: 18, color: Colors.red),
                                    onPressed: () =>
                                        setState(() => _blocks.removeAt(i)),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),

          // ─── Bottom Action Bar ───
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            decoration: BoxDecoration(
              color: tokens.surface,
              border:
                  Border(top: BorderSide(color: tokens.border, width: 1.5)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: PopButton(
                    label: 'Simpan Draft',
                    icon: Icons.save_rounded,
                    isPrimary: false,
                    isLoading: _isSaving,
                    onPressed: _isSaving ? null : () => _saveScript(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: PopButton(
                    label: 'Publish Episode',
                    icon: Icons.publish_rounded,
                    isPrimary: true,
                    isLoading: _isSaving,
                    onPressed:
                        _isSaving || _blocks.isEmpty ? null : _publishEpisode,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _toolButton({
    required String label,
    required IconData icon,
    required AppThemeTokens tokens,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: tokens.surfaceSecondary,
          borderRadius: BorderRadius.circular(tokens.buttonRadius),
          border: Border.all(color: tokens.border, width: 1.5),
        ),
        child: Row(
          children: [
            Icon(icon, size: 15, color: tokens.accent),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontFamily: tokens.displayFamily,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: tokens.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

