import 'dart:convert';
import 'package:flutter/material.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/image_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/user_message.dart';
import '../../../core/widgets/pop_panel.dart';
import '../../reader/widgets/modern_phone_player.dart';
import 'author_pro_screen.dart';

class ModernStudioScreen extends StatefulWidget {
  final int seriesId;
  final int episodeId;
  final String episodeTitle;
  final dynamic initialPhoneConfig;
  final dynamic initialAuScript;
  final bool isAuthorPro;

  const ModernStudioScreen({
    super.key,
    required this.seriesId,
    required this.episodeId,
    required this.episodeTitle,
    this.initialPhoneConfig,
    this.initialAuScript,
    this.isAuthorPro = false,
  });

  @override
  State<ModernStudioScreen> createState() => _ModernStudioScreenState();
}

class _ModernStudioScreenState extends State<ModernStudioScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isTestRigActive = false;
  bool _isSaving = false;

  // Tab 1 & 2: Phone Config
  final _clockCtrl = TextEditingController(text: '23:15');
  final _dateCtrl = TextEditingController(text: 'Sabtu, 4 November');
  final _wallpaperCtrl = TextEditingController();
  final _passcodeCtrl = TextEditingController();
  final _clueCtrl = TextEditingController(
    text: 'Petunjuk ada di bio Instagram atau tanggal penting cerita',
  );
  final Map<String, String> _appStatus = {
    'messages': 'active',
    'instagram': 'active',
    'notes': 'active',
    'photos': 'active',
    'safari': 'active',
  };

  // Tab 3: App Content
  final List<Map<String, dynamic>> _instaPosts = [];
  final List<Map<String, dynamic>> _notes = [];
  final List<Map<String, dynamic>> _photos = [];

  // Tab 4: Checkpoints & Linear Scenes
  final List<Map<String, dynamic>> _checkpoints = [];
  int _selectedCheckpointIdx = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _loadInitialState();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _clockCtrl.dispose();
    _dateCtrl.dispose();
    _wallpaperCtrl.dispose();
    _passcodeCtrl.dispose();
    _clueCtrl.dispose();
    super.dispose();
  }

  void _loadInitialState() {
    final cfg = parseJsonMap(widget.initialPhoneConfig);
    if ((cfg['story_clock'] ?? '').toString().isNotEmpty) {
      _clockCtrl.text = cfg['story_clock'].toString();
    }
    if ((cfg['story_date'] ?? '').toString().isNotEmpty) {
      _dateCtrl.text = cfg['story_date'].toString();
    }
    if ((cfg['wallpaper_url'] ?? '').toString().isNotEmpty) {
      _wallpaperCtrl.text = cfg['wallpaper_url'].toString();
    }
    if ((cfg['passcode'] ?? '').toString().isNotEmpty) {
      _passcodeCtrl.text = cfg['passcode'].toString();
    }
    if ((cfg['passcode_clue'] ?? '').toString().isNotEmpty) {
      _clueCtrl.text = cfg['passcode_clue'].toString();
    }
    if (cfg['app_status'] is Map) {
      for (final entry in (cfg['app_status'] as Map).entries) {
        _appStatus[entry.key.toString()] = entry.value.toString();
      }
    }

    for (final p in parseJsonList(cfg['instagram_posts'])) {
      if (p is Map) _instaPosts.add(Map<String, dynamic>.from(p));
    }
    for (final n in parseJsonList(cfg['notes'])) {
      if (n is Map) _notes.add(Map<String, dynamic>.from(n));
    }
    for (final ph in parseJsonList(cfg['photos'])) {
      if (ph is Map) _photos.add(Map<String, dynamic>.from(ph));
    }

    final script = parseJsonMap(widget.initialAuScript);
    final cps = script['checkpoints'];
    if (cps is List && cps.isNotEmpty) {
      for (final cp in cps) {
        if (cp is Map) {
          final scenesRaw = cp['scenes'] is List ? cp['scenes'] as List : [];
          _checkpoints.add({
            'id': cp['id'] ?? (_checkpoints.length + 1),
            'title': (cp['title'] ?? 'Checkpoint ${_checkpoints.length + 1}')
                .toString(),
            'scenes': scenesRaw
                .whereType<Map>()
                .map((s) => Map<String, dynamic>.from(s))
                .toList(),
          });
        }
      }
    }
    if (_checkpoints.isEmpty) {
      _checkpoints.add({
        'id': 1,
        'title': 'Checkpoint 1: Malam Hari',
        'scenes': <Map<String, dynamic>>[
          {
            'type': 'chat',
            'sender': 'Ares',
            'side': 'left',
            'text': 'Jangan tidur dulu. Ada yang harus aku kasih tahu.',
          },
        ],
      });
    }
  }

  int get _totalScenesCount {
    int total = 0;
    for (final cp in _checkpoints) {
      final sc = cp['scenes'];
      if (sc is List) total += sc.length;
    }
    return total;
  }

  Map<String, dynamic> _buildPhoneConfigPayload() => {
        'story_clock': _clockCtrl.text.trim().isEmpty
            ? '23:15'
            : _clockCtrl.text.trim(),
        'story_date': _dateCtrl.text.trim().isEmpty
            ? 'Sabtu, 4 November'
            : _dateCtrl.text.trim(),
        'wallpaper_url': _wallpaperCtrl.text.trim(),
        'passcode': _passcodeCtrl.text.trim(),
        'passcode_clue': _clueCtrl.text.trim(),
        'app_status': _appStatus,
        'instagram_posts': _instaPosts,
        'notes': _notes,
        'photos': _photos,
      };

  Map<String, dynamic> _buildAuScriptPayload() => {
        'checkpoints': _checkpoints,
        'instagram_posts': _instaPosts,
        'notes': _notes,
        'photos': _photos,
      };

  void _showAuthorProDialog(String reason) {
    AuthorProPaywall.showGate(
      context,
      featureTitle: 'Fitur Eksklusif Author Pro',
      description: reason,
    );
  }

  Future<bool> _saveAll({bool showToast = true}) async {
    setState(() => _isSaving = true);
    try {
      final seriesRes = await ApiService.put(
        ApiEndpoints.authorSeriesUpdate(widget.seriesId),
        body: {
          'au_type': 'modern',
          'phone_config': jsonEncode(_buildPhoneConfigPayload()),
        },
      );
      if (!seriesRes.success) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(userMessage(seriesRes))),
          );
        }
        return false;
      }

      final epRes = await ApiService.patch(
        ApiEndpoints.authorEpisodeUpdate(widget.episodeId),
        body: {
          'au_script': jsonEncode(_buildAuScriptPayload()),
        },
      );
      if (epRes.success) {
        if (showToast && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Simulasi HP AU Modern berhasil disimpan!'),
              backgroundColor: Colors.green,
            ),
          );
        }
        return true;
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(userMessage(epRes))),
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
    final ok = await _saveAll(showToast: false);
    if (!ok) return;
    setState(() => _isSaving = true);
    try {
      final res = await ApiService.post(
        ApiEndpoints.authorEpisodePublish(widget.episodeId),
        body: {},
      );
      if (res.success && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Episode AU Modern berhasil dipublish!'),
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
              'Studio HP AU Modern',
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
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: GestureDetector(
              onTap: () => setState(() => _isTestRigActive = !_isTestRigActive),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: _isTestRigActive ? tokens.accent : tokens.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: tokens.border, width: 1.5),
                ),
                child: Row(
                  children: [
                    Icon(
                      _isTestRigActive
                          ? Icons.build_rounded
                          : Icons.smartphone_rounded,
                      size: 15,
                      color:
                          _isTestRigActive ? Colors.white : tokens.textPrimary,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      _isTestRigActive ? 'Kembali ke Wizard' : 'Uji Coba HP',
                      style: TextStyle(
                        fontFamily: tokens.displayFamily,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: _isTestRigActive
                            ? Colors.white
                            : tokens.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
        ],
        bottom: _isTestRigActive
            ? null
            : TabBar(
                controller: _tabController,
                labelColor: tokens.accent,
                unselectedLabelColor: tokens.textSecondary,
                indicatorColor: tokens.accent,
                labelStyle: TextStyle(
                  fontFamily: tokens.displayFamily,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                ),
                tabs: const [
                  Tab(text: '1. Setup HP'),
                  Tab(text: '2. Passcode'),
                  Tab(text: '3. Aplikasi'),
                  Tab(text: '4. Adegan'),
                ],
              ),
      ),
      body: _isTestRigActive
          ? ModernPhonePlayer(
              seriesId: widget.seriesId,
              phoneConfig: _buildPhoneConfigPayload(),
              auScript: _buildAuScriptPayload(),
              isTestRig: true,
              localPasscodeForTestRig: _passcodeCtrl.text.trim(),
            )
          : Column(
              children: [
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      _buildTab1Setup(tokens),
                      _buildTab2Passcode(tokens),
                      _buildTab3Apps(tokens),
                      _buildTab4Sequencer(tokens),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                  decoration: BoxDecoration(
                    color: tokens.surface,
                    border: Border(
                        top: BorderSide(color: tokens.border, width: 1.5)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: PopButton(
                          label: 'Simpan Simulasi',
                          icon: Icons.save_rounded,
                          isPrimary: false,
                          isLoading: _isSaving,
                          onPressed: _isSaving ? null : () => _saveAll(),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: PopButton(
                          label: 'Publish Episode',
                          icon: Icons.publish_rounded,
                          isPrimary: true,
                          isLoading: _isSaving,
                          onPressed: _isSaving ? null : _publishEpisode,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  // ─── TAB 1: SETUP HP ───
  Widget _buildTab1Setup(AppThemeTokens tokens) {
    final appItems = [
      ('messages', 'Messages (Chat DM)', Icons.chat_bubble_outline_rounded),
      ('instagram', 'Instagram Feed', Icons.camera_alt_outlined),
      ('notes', 'Notes (Catatan Rahasia)', Icons.sticky_note_2_outlined),
      ('photos', 'Photos (Galeri Foto)', Icons.photo_library_outlined),
      ('safari', 'Checkpoints (Lompat Waktu)', Icons.explore_outlined),
    ];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const PopSectionTitle(
          title: 'Identitas Layar Ponsel Karakter',
          subtitle: 'Atur jam, tanggal, dan wallpaper di Lockscreen pembaca',
        ),
        const SizedBox(height: 14),
        PopPanel(
          padding: const EdgeInsets.all(14),
          borderRadius: tokens.cardRadius,
          shadowOffset: const Offset(2, 2),
          backgroundColor: tokens.surface,
          child: Column(
            children: [
              TextField(
                controller: _clockCtrl,
                decoration: const InputDecoration(
                  labelText: 'Jam Cerita di Lockscreen (mis. 23:15)',
                  prefixIcon: Icon(Icons.access_time_rounded),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _dateCtrl,
                decoration: const InputDecoration(
                  labelText: 'Tanggal Cerita (mis. Sabtu, 4 November)',
                  prefixIcon: Icon(Icons.calendar_today_rounded),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _wallpaperCtrl,
                readOnly: !widget.isAuthorPro,
                onTap: () {
                  if (!widget.isAuthorPro) {
                    _showAuthorProDialog(
                      'Wallpaper lockscreen kustom memerlukan langganan Author Pro.',
                    );
                  }
                },
                decoration: InputDecoration(
                  labelText: widget.isAuthorPro
                      ? 'URL Wallpaper HP (Opsional)'
                      : 'URL Wallpaper HP Kustom [PRO]',
                  hintText: 'https://...',
                  prefixIcon: const Icon(Icons.wallpaper_rounded),
                  suffixIcon: widget.isAuthorPro
                      ? IconButton(
                          tooltip: 'Unggah Wallpaper ke Cloud R2',
                          icon: const Icon(Icons.cloud_upload_outlined, size: 20),
                          onPressed: () async {
                            final url = await ImageService.pickAndUploadToR2();
                            if (url != null && mounted) {
                              setState(() => _wallpaperCtrl.text = url);
                            }
                          },
                        )
                      : const Icon(Icons.lock_outline_rounded, size: 18),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        const PopSectionTitle(
          title: 'Matriks Aplikasi Homescreen',
          subtitle: 'Pilih aplikasi mana saja yang tampil di layar HP karakter',
        ),
        const SizedBox(height: 12),
        PopPanel(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          borderRadius: tokens.cardRadius,
          shadowOffset: const Offset(2, 2),
          backgroundColor: tokens.surface,
          child: Column(
            children: [
              for (final item in appItems)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: Icon(item.$3, color: tokens.accent, size: 20),
                  title: Text(
                    item.$2,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  subtitle: Text(
                    _appStatus[item.$1] == 'hidden'
                        ? 'Disembunyikan dari Homescreen'
                        : 'Aktif (Bisa dibuka pembaca)',
                    style: TextStyle(fontSize: 11.5, color: tokens.textSecondary),
                  ),
                  value: _appStatus[item.$1] != 'hidden',
                  activeTrackColor: tokens.accent,
                  onChanged: item.$1 == 'messages'
                      ? null
                      : (v) {
                          if (!widget.isAuthorPro && !v) {
                            _showAuthorProDialog(
                              'Kustomisasi menyembunyikan aplikasi Homescreen memerlukan akun Author Pro.',
                            );
                            return;
                          }
                          setState(() {
                            _appStatus[item.$1] = v ? 'active' : 'hidden';
                          });
                        },
                ),
            ],
          ),
        ),
      ],
    );
  }

  // ─── TAB 2: PASSCODE & CLUE ───
  Widget _buildTab2Passcode(AppThemeTokens tokens) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const PopSectionTitle(
          title: 'Teka-Teki Passcode Lockscreen',
          subtitle:
              'Kosongkan PIN jika ponsel tidak dikunci. Isi 4 atau 6 angka untuk memberi tantangan ke pembaca.',
        ),
        const SizedBox(height: 14),
        PopPanel(
          padding: const EdgeInsets.all(14),
          borderRadius: tokens.cardRadius,
          shadowOffset: const Offset(2, 2),
          backgroundColor: tokens.surface,
          child: Column(
            children: [
              TextField(
                controller: _passcodeCtrl,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration: const InputDecoration(
                  labelText: 'Kode PIN Rahasia (4 atau 6 digit angka)',
                  hintText: 'mis. 0411',
                  prefixIcon: Icon(Icons.pin_outlined),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _clueCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Petunjuk (Clue) untuk Pembaca',
                  hintText: 'mis. Tanggal pertama kali kita bertemu di stasiun',
                  prefixIcon: Icon(Icons.lightbulb_outline_rounded),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ─── TAB 3: KONTEN APLIKASI (IG, NOTES, PHOTOS) ───
  Widget _buildTab3Apps(AppThemeTokens tokens) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Instagram
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Expanded(
              child: PopSectionTitle(
                title: 'Feed Instagram Karakter',
                subtitle: 'Postingan foto dan caption di aplikasi Instagram',
              ),
            ),
            IconButton(
              icon: Icon(Icons.add_circle_rounded, color: tokens.accent),
              onPressed: () => _addInstaPostDialog(tokens),
            ),
          ],
        ),
        for (int i = 0; i < _instaPosts.length; i++)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.camera_alt_outlined),
            title: Text('@${_instaPosts[i]['handle']}'),
            subtitle: Text((_instaPosts[i]['caption'] ?? '').toString()),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline, color: Colors.red),
              onPressed: () => setState(() => _instaPosts.removeAt(i)),
            ),
          ),
        const Divider(height: 28),

        // Notes
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Expanded(
              child: PopSectionTitle(
                title: 'Catatan Rahasia (Notes)',
                subtitle: 'Buku harian atau draf pesan yang belum terkirim',
              ),
            ),
            IconButton(
              icon: Icon(Icons.add_circle_rounded, color: tokens.accent),
              onPressed: () => _addNoteDialog(tokens),
            ),
          ],
        ),
        for (int i = 0; i < _notes.length; i++)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              _notes[i]['locked'] == true
                  ? Icons.lock_rounded
                  : Icons.sticky_note_2_outlined,
            ),
            title: Text((_notes[i]['title'] ?? '').toString()),
            subtitle: Text(
              (_notes[i]['body'] ?? '').toString(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: IconButton(
              tooltip: 'Hapus Catatan',
              icon: const Icon(Icons.delete_outline, color: Colors.red),
              onPressed: () => setState(() => _notes.removeAt(i)),
            ),
          ),
        const Divider(height: 28),

        // Photos
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Expanded(
              child: PopSectionTitle(
                title: 'Galeri Foto Karakter (Photos)',
                subtitle: 'Bukti foto atau kenangan di aplikasi Photos',
              ),
            ),
            IconButton(
              tooltip: 'Tambah Foto Galeri',
              icon: Icon(Icons.add_circle_rounded, color: tokens.accent),
              onPressed: () => _addPhotoDialog(tokens),
            ),
          ],
        ),
        for (int i = 0; i < _photos.length; i++)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.photo_library_outlined),
            title: Text(
              (_photos[i]['caption'] ?? 'Foto #${i + 1}').toString(),
            ),
            subtitle: Text(
              (_photos[i]['image_url'] ?? '').toString(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: IconButton(
              tooltip: 'Hapus Foto',
              icon: const Icon(Icons.delete_outline, color: Colors.red),
              onPressed: () => setState(() => _photos.removeAt(i)),
            ),
          ),
      ],
    );
  }

  void _addPhotoDialog(AppThemeTokens tokens) {
    final urlCtrl = TextEditingController();
    final capCtrl = TextEditingController();

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tambah Foto ke Galeri'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: urlCtrl,
              decoration: InputDecoration(
                labelText: 'URL Gambar Foto (Cloudflare R2)',
                hintText: 'https://...',
                suffixIcon: IconButton(
                  tooltip: 'Unggah Foto ke Cloud R2',
                  icon: const Icon(Icons.cloud_upload_outlined, size: 20),
                  onPressed: () async {
                    final url = await ImageService.pickAndUploadToR2();
                    if (url != null) {
                      urlCtrl.text = url;
                    }
                  },
                ),
              ),
            ),
            TextField(
              controller: capCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Keterangan / Tanggal Foto',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () {
              setState(() {
                _photos.add({
                  'image_url': urlCtrl.text.trim(),
                  'caption': capCtrl.text.trim(),
                });
              });
              Navigator.pop(ctx);
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }

  void _addInstaPostDialog(AppThemeTokens tokens) {
    final handleCtrl = TextEditingController(text: 'ares_pratama');
    final urlCtrl = TextEditingController();
    final capCtrl = TextEditingController();

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tambah Postingan Instagram'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: handleCtrl,
              decoration: const InputDecoration(labelText: 'Username @handle'),
            ),
            TextField(
              controller: urlCtrl,
              decoration: InputDecoration(
                labelText: 'URL Foto (Cloudflare R2)',
                hintText: 'https://...',
                suffixIcon: IconButton(
                  tooltip: 'Unggah Foto ke Cloud R2',
                  icon: const Icon(Icons.cloud_upload_outlined, size: 20),
                  onPressed: () async {
                    final url = await ImageService.pickAndUploadToR2();
                    if (url != null) {
                      urlCtrl.text = url;
                    }
                  },
                ),
              ),
            ),
            TextField(
              controller: capCtrl,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Caption'),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          FilledButton(
            onPressed: () {
              setState(() {
                _instaPosts.add({
                  'handle': handleCtrl.text.trim(),
                  'image_url': urlCtrl.text.trim(),
                  'caption': capCtrl.text.trim(),
                });
              });
              Navigator.pop(ctx);
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }

  void _addNoteDialog(AppThemeTokens tokens) {
    final titleCtrl = TextEditingController();
    final bodyCtrl = TextEditingController();
    bool locked = false;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => AlertDialog(
          title: const Text('Tambah Catatan Notes'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(labelText: 'Judul Catatan'),
              ),
              TextField(
                controller: bodyCtrl,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Isi Catatan'),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: locked,
                title: const Text('Kunci sampai adegan tertentu',
                    style: TextStyle(fontSize: 12.5)),
                onChanged: (v) => setModal(() => locked = v ?? false),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Batal')),
            FilledButton(
              onPressed: () {
                setState(() {
                  _notes.add({
                    'id': '${_notes.length + 1}',
                    'title': titleCtrl.text.trim(),
                    'body': bodyCtrl.text.trim(),
                    'locked': locked,
                  });
                });
                Navigator.pop(ctx);
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  // ─── TAB 4: LINEAR SCRIPT SEQUENCER ───
  Widget _buildTab4Sequencer(AppThemeTokens tokens) {
    final currentCp =
        _checkpoints[_selectedCheckpointIdx.clamp(0, _checkpoints.length - 1)];
    final scenes = (currentCp['scenes'] as List).cast<Map<String, dynamic>>();

    return Column(
      children: [
        // Quota Banner + Checkpoint Selector
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          color: tokens.surfaceSecondary,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    widget.isAuthorPro
                        ? 'Author Pro: Checkpoint & Adegan Tanpa Batas'
                        : 'Kuota Free: ${_checkpoints.length}/3 Checkpoint • $_totalScenesCount/15 Adegan',
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: tokens.textPrimary,
                    ),
                  ),
                  GestureDetector(
                    onTap: () {
                      if (!widget.isAuthorPro && _checkpoints.length >= 3) {
                        _showAuthorProDialog(
                          'Akun gratis dibatasi maksimal 3 Checkpoint per episode AU Modern.',
                        );
                        return;
                      }
                      setState(() {
                        _checkpoints.add({
                          'id': _checkpoints.length + 1,
                          'title': 'Checkpoint ${_checkpoints.length + 1}',
                          'scenes': <Map<String, dynamic>>[],
                        });
                        _selectedCheckpointIdx = _checkpoints.length - 1;
                      });
                    },
                    child: PopTag(
                      label: '+ Checkpoint',
                      icon: Icons.add_rounded,
                      isAccent: true,
                      fontSize: 9.5,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: List.generate(_checkpoints.length, (i) {
                    final active = i == _selectedCheckpointIdx;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(
                            (_checkpoints[i]['title'] ?? 'CP ${i + 1}')
                                .toString()),
                        selected: active,
                        onSelected: (_) =>
                            setState(() => _selectedCheckpointIdx = i),
                      ),
                    );
                  }),
                ),
              ),
            ],
          ),
        ),

        // Scene Adder Bar
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              ActionChip(
                avatar: const Icon(Icons.chat_bubble_outline, size: 15),
                label: const Text('+ Chat DM'),
                onPressed: () => _addSceneDialog('chat', scenes),
              ),
              ActionChip(
                avatar: const Icon(Icons.phone_in_talk_outlined, size: 15),
                label: const Text('+ Telepon Masuk'),
                onPressed: () => _addSceneDialog('call', scenes),
              ),
              ActionChip(
                avatar: const Icon(Icons.lock_open_rounded, size: 15),
                label: const Text('+ Buka Kunci Notes'),
                onPressed: () => _addSceneDialog('note_unlock', scenes),
              ),
              ActionChip(
                avatar: const Icon(Icons.power_settings_new_rounded, size: 15),
                label: const Text('+ Ending Layar Hitam'),
                onPressed: () => _addSceneDialog('ending', scenes),
              ),
            ],
          ),
        ),

        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: scenes.length,
            itemBuilder: (context, i) {
              final s = scenes[i];
              final rawType = (s['type'] ?? 'chat').toString().toLowerCase();
              final type = rawType.toUpperCase();
              final sender = (s['sender'] ?? s['caller'] ?? '').toString();
              final text =
                  (s['text'] ?? s['transcript'] ?? '').toString();

              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: PopPanel(
                  onTap: () => _addSceneDialog(
                    rawType,
                    scenes,
                    editIndex: i,
                    existing: s,
                  ),
                  padding: const EdgeInsets.all(12),
                  borderRadius: tokens.cardRadius,
                  shadowOffset: const Offset(2, 2),
                  backgroundColor: tokens.surface,
                  child: Row(
                    children: [
                      PopTag(
                        label: '${i + 1}. $type',
                        isAccent: type == 'CALL' || type == 'NOTE_UNLOCK',
                        fontSize: 9,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (sender.isNotEmpty && rawType != 'ending')
                              Text(
                                sender,
                                style: TextStyle(
                                  fontFamily: tokens.displayFamily,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                ),
                              ),
                            Text(
                              text,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: tokens.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (i > 0)
                        IconButton(
                          tooltip: 'Geser ke Atas',
                          icon: const Icon(
                            Icons.keyboard_arrow_up_rounded,
                            size: 20,
                          ),
                          onPressed: () {
                            setState(() {
                              final item = scenes.removeAt(i);
                              scenes.insert(i - 1, item);
                            });
                          },
                        ),
                      if (i < scenes.length - 1)
                        IconButton(
                          tooltip: 'Geser ke Bawah',
                          icon: const Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 20,
                          ),
                          onPressed: () {
                            setState(() {
                              final item = scenes.removeAt(i);
                              scenes.insert(i + 1, item);
                            });
                          },
                        ),
                      IconButton(
                        tooltip: 'Hapus Adegan',
                        icon: const Icon(Icons.delete_outline,
                            size: 18, color: Colors.red),
                        onPressed: () => setState(() => scenes.removeAt(i)),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  void _addSceneDialog(
    String type,
    List<Map<String, dynamic>> targetScenes, {
    int? editIndex,
    Map<String, dynamic>? existing,
  }) {
    final isEditing = editIndex != null;
    if (!isEditing && !widget.isAuthorPro && _totalScenesCount >= 15) {
      _showAuthorProDialog(
        'Akun gratis dibatasi maksimal 15 adegan per episode AU Modern.',
      );
      return;
    }

    final senderCtrl = TextEditingController(
      text: (existing?['sender'] ?? existing?['caller'] ?? 'Ares').toString(),
    );
    final textCtrl = TextEditingController(
      text: (existing?['text'] ?? existing?['transcript'] ?? '').toString(),
    );
    final audioCtrl = TextEditingController(
      text: (existing?['audio_url'] ?? '').toString(),
    );
    final noteIdCtrl = TextEditingController(
      text: (existing?['note_id'] ?? '1').toString(),
    );
    final existingOptions = existing?['options'] is List
        ? (existing!['options'] as List).join(', ')
        : '';
    final optionsCtrl = TextEditingController(text: existingOptions);
    bool isRightSide = existing?['side'] == 'right';

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => AlertDialog(
          title: Text(
            isEditing
                ? 'Edit Adegan ${type.toUpperCase()}'
                : type == 'call'
                    ? 'Tambah Panggilan Telepon'
                    : type == 'note_unlock'
                        ? 'Buka Kunci Catatan Notes'
                        : type == 'ending'
                            ? 'Tambah Ending Layar Hitam'
                            : 'Tambah Pesan Chat',
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (type == 'chat' || type == 'call')
                  TextField(
                    controller: senderCtrl,
                    decoration: InputDecoration(
                      labelText:
                          type == 'call' ? 'Nama Penelepon' : 'Nama Pengirim',
                    ),
                  ),
                if (type == 'chat')
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: isRightSide,
                    title: const Text('Pesan dari POV pemilik HP (Kanan)',
                        style: TextStyle(fontSize: 12.5)),
                    onChanged: (v) => setModal(() => isRightSide = v),
                  ),
                if (type == 'note_unlock')
                  TextField(
                    controller: noteIdCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nomor / ID Catatan Notes yang Dibuka',
                      hintText: 'mis. 1',
                    ),
                  ),
                TextField(
                  controller: textCtrl,
                  maxLines: 3,
                  decoration: InputDecoration(
                    labelText: type == 'call'
                        ? 'Transkrip Suara Panggilan'
                        : type == 'note_unlock'
                            ? 'Pesan Notifikasi Pembuka Catatan'
                            : type == 'ending'
                                ? 'Monolog Penutup di Layar Hitam'
                                : 'Isi Pesan Chat',
                  ),
                ),
                if (type == 'chat') ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: optionsCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Pilihan Balasan Pembaca (Opsional)',
                      hintText: 'Pisahkan dengan koma, mis. Jujur, Bohong',
                    ),
                  ),
                ],
                if (type == 'call') ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: audioCtrl,
                    readOnly: !widget.isAuthorPro,
                    onTap: () {
                      if (!widget.isAuthorPro) {
                        _showAuthorProDialog(
                          'Audio panggilan telepon kustom memerlukan akun Author Pro.',
                        );
                      }
                    },
                    decoration: const InputDecoration(
                      labelText: 'URL Audio Suara [PRO]',
                      suffixIcon: Icon(Icons.lock_outline_rounded, size: 18),
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Batal')),
            FilledButton(
              onPressed: () {
                final opts = optionsCtrl.text
                    .split(',')
                    .map((e) => e.trim())
                    .where((e) => e.isNotEmpty)
                    .toList();
                final newScene = <String, dynamic>{
                  'type': type,
                  'sender': senderCtrl.text.trim(),
                  'caller': senderCtrl.text.trim(),
                  'side': isRightSide ? 'right' : 'left',
                  'text': textCtrl.text.trim().isEmpty && type == 'note_unlock'
                      ? 'Catatan rahasia #${noteIdCtrl.text.trim()} telah terbuka di Notes.'
                      : textCtrl.text.trim(),
                  'transcript': textCtrl.text.trim(),
                  if (type == 'note_unlock')
                    'note_id': noteIdCtrl.text.trim().isEmpty
                        ? '1'
                        : noteIdCtrl.text.trim(),
                  if (opts.isNotEmpty) 'options': opts,
                  if (audioCtrl.text.trim().isNotEmpty)
                    'audio_url': audioCtrl.text.trim(),
                };
                setState(() {
                  if (isEditing) {
                    targetScenes[editIndex] = newScene;
                  } else {
                    targetScenes.add(newScene);
                  }
                });
                Navigator.pop(ctx);
              },
              child: Text(isEditing ? 'Simpan' : 'Tambah'),
            ),
          ],
        ),
      ),
    );
  }
}

