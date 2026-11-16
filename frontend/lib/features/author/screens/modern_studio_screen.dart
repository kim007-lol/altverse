import 'dart:convert';
import 'package:flutter/material.dart';
import '../../../core/constants/api_endpoints.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/image_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/user_message.dart';
import '../../../core/widgets/pop_panel.dart';
import '../../reader/widgets/modern_phone_player.dart';

/// Lima langkah wizard studio AU Modern. Urutannya mengikuti alur yang sudah
/// terbukti di referensi: detail, karakter, tulis, coba, terbitkan.
const List<String> kModernStudioSteps = [
  'Detail cerita',
  'Karakter',
  'Tulis cerita',
  'Coba sebagai pembaca',
  'Terbitkan',
];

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
  bool _isStoryMapMode = false;

  // Step 1: Phone & Story Basics
  final _clockCtrl = TextEditingController(text: '23:15');
  final _dateCtrl = TextEditingController(text: 'Sabtu, 4 November');
  final _ownerCtrl = TextEditingController(text: 'Laras');
  final _cityCtrl = TextEditingController(text: 'Jakarta');
  final _weatherTempCtrl = TextEditingController(text: '24°');
  final _weatherCondCtrl = TextEditingController(text: 'Hujan Ringan');
  final _wallpaperCtrl = TextEditingController();
  final _passcodeCtrl = TextEditingController();
  final _clueCtrl = TextEditingController(
    text: 'Petunjuk ada di bio Instagram atau tanggal penting cerita',
  );
  String _appearance = 'dark';
  String _chatAppStyle = 'whatsapp';
  String _secondaryChatApp = 'line';
  bool _allowReaderName = true;

  final Map<String, String> _appStatus = {
    'messages': 'active',
    'instagram': 'active',
    'x': 'active',
    'notes': 'active',
    'photos': 'active',
    'safari': 'active',
    'phone': 'active',
    'weather': 'active',
    'calendar': 'active',
    'music': 'active',
    'settings': 'active',
  };

  // Step 2: Characters
  final List<Map<String, dynamic>> _characters = [];
  String _quickSender = 'Ares';
  bool _quickIsOwnerPov = false;
  final _quickTextCtrl = TextEditingController();

  // Step 3: Checkpoints & Linear Scenes
  final List<Map<String, dynamic>> _checkpoints = [];
  int _selectedCheckpointIdx = 0;

  // Step 4: App Content
  final List<Map<String, dynamic>> _instaPosts = [];
  final List<Map<String, dynamic>> _xPosts = [];
  final List<Map<String, dynamic>> _notes = [];
  final List<Map<String, dynamic>> _photos = [];

  // Step 5: Publish & Revision
  final _slugCtrl = TextEditingController();
  final _revisionCtrl = TextEditingController(text: '1');

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: kModernStudioSteps.length, vsync: this);
    _loadInitialState();
    _loadSchemaContract();
  }

  /// Kontrak skema dari server: katalog aplikasi, tipe adegan, dan batas
  /// kuota. Dipakai supaya Studio ini dan Studio web memakai daftar yang sama.
  ///
  /// Kalau permintaan gagal, studio tetap jalan memakai katalog bawaan. Ini
  /// bukan data kritis, hanya penyeragaman pilihan.
  Map<String, dynamic>? _schemaContract;

  Future<void> _loadSchemaContract() async {
    try {
      final res = await ApiService.get(ApiEndpoints.authorAuSchema);
      if (!res.success) return;
      final data = res.data;
      if (data is! Map) return;
      if (!mounted) return;
      setState(() => _schemaContract = Map<String, dynamic>.from(data));
    } catch (_) {}
  }

  /// Menyusun daftar pilihan aplikasi dari kontrak server.
  ///
  /// Mengembalikan null bila kontrak belum ada, sehingga pemanggil memakai
  /// daftar bawaan. Hanya id yang punya padanan tampilan di player yang
  /// disertakan, supaya author tidak bisa memilih ikon yang tidak bisa dibuka.
  List<(String, String, String)>? _appItemsFromContract() {
    final apps = _schemaContract?['apps'];
    if (apps is! Map || apps.isEmpty) return null;

    const meta = <String, (String, String)>{
      'chat': ('messages', 'Messages / Chat Utama'),
      'instagram': ('instagram', 'Instagram Feed'),
      'social': ('x', 'X / Twitter Timeline'),
      'notes': ('notes', 'Notes (Catatan Rahasia)'),
      'photos': ('photos', 'Photos (Galeri Foto)'),
      'browser': ('safari', 'Safari (Lompat Checkpoint)'),
      'phone': ('phone', 'Phone (Dialer & Panggilan)'),
      'weather': ('weather', 'Weather (Cuaca Kota)'),
      'calendar': ('calendar', 'Calendar (Agenda Karakter)'),
      'music': ('music', 'Apple Music / BGM'),
    };

    final out = <(String, String, String)>[];
    for (final entry in meta.entries) {
      if (!apps.containsKey(entry.key)) continue;
      out.add((entry.value.$1, entry.value.$2, entry.key));
    }
    return out.isEmpty ? null : out;
  }

  @override
  void dispose() {
    _tabController.dispose();
    _clockCtrl.dispose();
    _dateCtrl.dispose();
    _ownerCtrl.dispose();
    _cityCtrl.dispose();
    _weatherTempCtrl.dispose();
    _weatherCondCtrl.dispose();
    _wallpaperCtrl.dispose();
    _passcodeCtrl.dispose();
    _clueCtrl.dispose();
    _quickTextCtrl.dispose();
    _slugCtrl.dispose();
    _revisionCtrl.dispose();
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
    if ((cfg['phone_owner'] ?? '').toString().isNotEmpty) {
      _ownerCtrl.text = cfg['phone_owner'].toString();
    }
    if ((cfg['city'] ?? '').toString().isNotEmpty) {
      _cityCtrl.text = cfg['city'].toString();
    }
    if ((cfg['weather_temp'] ?? '').toString().isNotEmpty) {
      _weatherTempCtrl.text = cfg['weather_temp'].toString();
    }
    if ((cfg['weather_cond'] ?? '').toString().isNotEmpty) {
      _weatherCondCtrl.text = cfg['weather_cond'].toString();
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
    if ((cfg['appearance'] ?? '').toString().isNotEmpty) {
      _appearance = cfg['appearance'].toString();
    }
    if ((cfg['chat_app'] ?? '').toString().isNotEmpty) {
      _chatAppStyle = cfg['chat_app'].toString();
    }
    if ((cfg['secondary_chat_app'] ?? '').toString().isNotEmpty) {
      _secondaryChatApp = cfg['secondary_chat_app'].toString();
    }
    if (cfg['allow_reader_name'] != null) {
      _allowReaderName =
          cfg['allow_reader_name'] == true || cfg['allow_reader_name'] == 'true';
    }
    if ((cfg['slug'] ?? '').toString().isNotEmpty) {
      _slugCtrl.text = cfg['slug'].toString();
    }
    if ((cfg['revision'] ?? '').toString().isNotEmpty) {
      _revisionCtrl.text = cfg['revision'].toString();
    }
    if (cfg['app_status'] is Map) {
      for (final entry in (cfg['app_status'] as Map).entries) {
        _appStatus[entry.key.toString()] = entry.value.toString();
      }
    }

    for (final c in parseJsonList(cfg['characters'])) {
      if (c is Map) _characters.add(Map<String, dynamic>.from(c));
    }
    if (_characters.isEmpty) {
      _characters.addAll([
        {'name': 'Ares', 'handle': 'ares_pratama', 'role': 'contact'},
        {'name': _ownerCtrl.text, 'handle': 'larasati_', 'role': 'owner'},
      ]);
    }
    _quickSender = (_characters.first['name'] ?? 'Ares').toString();

    for (final p in parseJsonList(cfg['instagram_posts'])) {
      if (p is Map) _instaPosts.add(Map<String, dynamic>.from(p));
    }
    for (final x in parseJsonList(cfg['x_posts'])) {
      if (x is Map) _xPosts.add(Map<String, dynamic>.from(x));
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

  Map<String, dynamic> _buildPhoneConfigPayload() => {
        'story_clock':
            _clockCtrl.text.trim().isEmpty ? '23:15' : _clockCtrl.text.trim(),
        'story_date': _dateCtrl.text.trim().isEmpty
            ? 'Sabtu, 4 November'
            : _dateCtrl.text.trim(),
        'phone_owner':
            _ownerCtrl.text.trim().isEmpty ? 'Laras' : _ownerCtrl.text.trim(),
        'city':
            _cityCtrl.text.trim().isEmpty ? 'Jakarta' : _cityCtrl.text.trim(),
        'weather_temp': _weatherTempCtrl.text.trim().isEmpty
            ? '24°'
            : _weatherTempCtrl.text.trim(),
        'weather_cond': _weatherCondCtrl.text.trim().isEmpty
            ? 'Hujan Ringan'
            : _weatherCondCtrl.text.trim(),
        'wallpaper_url': _wallpaperCtrl.text.trim(),
        'passcode': _passcodeCtrl.text.trim(),
        'passcode_clue': _clueCtrl.text.trim(),
        'appearance': _appearance,
        'chat_app': _chatAppStyle,
        'secondary_chat_app': _secondaryChatApp,
        'allow_reader_name': _allowReaderName,
        'app_status': _appStatus,
        if (_slugCtrl.text.trim().isNotEmpty) 'slug': _slugCtrl.text.trim(),
        'revision': int.tryParse(_revisionCtrl.text.trim()) ?? 1,
        // 'characters' sengaja TIDAK ditulis di sini. Karakter adalah kolom
        // tersendiri di cnt_series.characters, dan menyalinnya ke phone_config
        // membuat dua sumber kebenaran yang bisa berbeda. Cerita lama yang
        // masih menyimpannya di phone_config tetap terbaca lewat normalizer.
        'instagram_posts': _instaPosts,
        'x_posts': _xPosts,
        'notes': _notes,
        'photos': _photos,
      };

  Map<String, dynamic> _buildAuScriptPayload() => {
        'revision': int.tryParse(_revisionCtrl.text.trim()) ?? 1,
        'checkpoints': _checkpoints,
        'instagram_posts': _instaPosts,
        'x_posts': _xPosts,
        'notes': _notes,
        'photos': _photos,
      };

  Future<bool> _saveAll({bool showToast = true}) async {
    final pin = _passcodeCtrl.text.trim();
    if (pin.isNotEmpty && !RegExp(r'^[0-9]{4,8}$').hasMatch(pin)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Kode buka harus 4 sampai 8 digit angka.'),
          ),
        );
      }
      return false;
    }
    final slug = _slugCtrl.text.trim();
    if (slug.isNotEmpty &&
        (slug.length > 80 ||
            !RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$').hasMatch(slug))) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Nama tautan publik hanya boleh berisi huruf kecil, angka, dan tanda hubung tunggal (maksimal 80 karakter).',
            ),
          ),
        );
      }
      return false;
    }
    setState(() => _isSaving = true);
    try {
      final seriesBody = <String, dynamic>{
        'au_type': 'modern',
        'phone_config': jsonEncode(_buildPhoneConfigPayload()),
        'characters': jsonEncode(_characters),
      };
      if (slug.isNotEmpty) {
        seriesBody['au_published_slug'] = slug;
      }
      final seriesRes = await ApiService.put(
        ApiEndpoints.authorSeriesUpdate(widget.seriesId),
        body: seriesBody,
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

  Future<void> _applyModernTemplate() async {
    if (_checkpoints.isNotEmpty || _characters.isNotEmpty) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Terapkan Template AU Modern?'),
          content: const Text(
            'Menerapkan template akan menggantikan karakter dan skenario checkpoint yang sudah ada di editor ini.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Terapkan'),
            ),
          ],
        ),
      );
      if (confirm != true || !mounted) return;
    }
    _applyModernTemplateNow();
  }

  void _applyModernTemplateNow() {
    setState(() {
      _ownerCtrl.text = 'Klara';
      _clockCtrl.text = '23:45';
      _dateCtrl.text = 'Sabtu, 9 November';
      _passcodeCtrl.text = '1109';
      _clueCtrl.text = 'Tanggal penting dalam cerita (1109)';
      _chatAppStyle = 'whatsapp';
      _secondaryChatApp = 'line';
      _allowReaderName = true;
      _appearance = 'dark';
      _characters.clear();
      _characters.addAll([
        {'id': 'char_klara', 'name': 'Klara', 'handle': 'klara_aurora', 'role': 'owner', 'color': '#EC4899'},
        {'id': 'char_saka', 'name': 'Saka', 'handle': 'saka_p', 'role': 'contact', 'color': '#38BDF8'},
        {'id': 'char_ray', 'name': 'Detektif Ray', 'handle': 'ray_investigator', 'role': 'contact', 'color': '#10B981'},
      ]);
      _checkpoints.clear();
      _checkpoints.addAll([
        {
          'title': 'Checkpoint 1: Misteri Cyber-Room',
          'scenes': [
            {
              'id': 'sc_1',
              'scene_type': 'chat',
              'app': 'whatsapp',
              'sender': 'char_saka',
              'text': 'Klara! Jangan buka file yang dikirimkan Ray di grup tadi!',
              'atmosphere': {
                'transition_text': 'Pukul 23:45 WIB. Hujan deras mengguyur kota, ketika layar ponsel Klara tiba-tiba menyala sendiri...',
                'sound_effect': 'whisper',
              },
            },
            {
              'id': 'sc_2',
              'scene_type': 'chat',
              'app': 'whatsapp',
              'sender': 'char_klara',
              'text': 'Kenapa Saka? Aku baru saja mau mengunduhnya...',
              'drafts': ['Sebenarnya aku sudah membacanya...', 'Kenapa panik sekali?'],
            },
            {
              'id': 'sc_3',
              'scene_type': 'post_on_x',
              'app': 'x',
              'sender': 'char_klara',
              'title_text': 'Trending: Altverse Cyber Alert',
              'text': 'BREAKING: Terdeteksi aktivitas misterius di server Altverse malam ini. Siapapun pemilik ID #1109 harap segera mengamankan sistem!',
            },
            {
              'id': 'sc_4',
              'scene_type': 'bank',
              'app': 'bank',
              'sender': 'char_klara',
              'title_text': 'AltBank Instant Notification',
              'text': 'Dana Masuk: Rp 5.000.000 dari REK-ANONIM-99. Catatan: "Gunakan dana ini untuk evakuasi {{reader_name}} sekarang."',
            },
            {
              'id': 'sc_5',
              'scene_type': 'reply_choices',
              'app': 'whatsapp',
              'sender': 'char_klara',
              'text': 'Apa tindakan terbaik yang harus diambil Klara sekarang?',
              'options': [
                {'label': 'Hubungi Detektif Ray sekarang!', 'next_scene': 'sc_6'},
                {'label': 'Abaikan dan selidiki rekening', 'next_scene': 'sc_6'},
              ],
            },
            {
              'id': 'sc_6',
              'scene_type': 'incoming_call',
              'app': 'phone',
              'sender': 'char_ray',
              'text': 'Klara, dengarkan aku baik-baik! Tinggalkan tempat itu sekarang!',
            },
          ],
        },
      ]);
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Template AU Modern berhasil diterapkan!'),
        backgroundColor: Colors.green,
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
              'AU Creator Studio (iOS 26)',
              style: TextStyle(
                fontFamily: tokens.displayFamily,
                fontSize: 16.5,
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
            tooltip: 'Terapkan Template Modern',
            icon: Icon(Icons.auto_awesome_rounded, color: tokens.accent),
            onPressed: _applyModernTemplate,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: GestureDetector(
              onTap: () => setState(() => _isTestRigActive = !_isTestRigActive),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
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
                      _isTestRigActive ? 'Kembali ke Studio' : 'Try as Reader',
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
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                labelColor: tokens.accent,
                unselectedLabelColor: tokens.textSecondary,
                indicatorColor: tokens.accent,
                labelStyle: TextStyle(
                  fontFamily: tokens.displayFamily,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                ),
                tabs: const [
                  Tab(text: '1. Setup HP & PIN'),
                  Tab(text: '2. Karakter'),
                  Tab(text: '3. Tulis Cerita'),
                  Tab(text: '4. Aplikasi HP'),
                  Tab(text: '5. Terbitkan'),
                ],
              ),
      ),
      body: _isTestRigActive
          ? ModernPhonePlayer(
              seriesId: widget.seriesId,
              episodeId: widget.episodeId,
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
                      _buildTab2Characters(tokens),
                      _buildTab3StorySequencer(tokens),
                      _buildTab4Apps(tokens),
                      _buildTab5Publish(tokens),
                    ],
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Container(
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
                            label: 'Simpan Studio',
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
                ),
              ],
            ),
    );
  }

  // ─── TAB 1: SETUP HP & PASSCODE ───
  Widget _buildTab1Setup(AppThemeTokens tokens) {
    // Daftar aplikasi diambil dari kontrak server bila tersedia, supaya
    // Studio app dan Studio web menawarkan ikon yang sama. Bila kontrak belum
    // dimuat atau gagal, daftar bawaan di bawah yang dipakai agar studio tetap
    // bisa dipakai.
    final appItems = _appItemsFromContract() ?? const [
      ('messages', 'Messages / Chat Utama', 'whatsapp'),
      ('instagram', 'Instagram Feed', 'instagram'),
      ('x', 'X / Twitter Timeline', 'x'),
      ('notes', 'Notes (Catatan Rahasia)', 'notes'),
      ('photos', 'Photos (Galeri Foto)', 'photos'),
      ('safari', 'Safari (Lompat Checkpoint)', 'safari'),
      ('phone', 'Phone (Dialer & Panggilan)', 'phone'),
      ('weather', 'Weather (Cuaca Kota)', 'weather'),
      ('calendar', 'Calendar (Agenda Karakter)', 'calendar'),
      ('music', 'Apple Music / BGM', 'music'),
    ];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const PopSectionTitle(
          title: '1. Identitas HP Karakter & Lockscreen',
          subtitle:
              'Atur nama pemilik HP, jam, tanggal, cuaca widget, dan tampilan iOS 26 Liquid Glass',
        ),
        const SizedBox(height: 12),
        PopPanel(
          padding: const EdgeInsets.all(14),
          borderRadius: tokens.cardRadius,
          shadowOffset: const Offset(2, 2),
          backgroundColor: tokens.surface,
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _ownerCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Pemilik HP',
                        hintText: 'mis. Laras',
                        prefixIcon: Icon(Icons.person_outline_rounded, size: 20),
                        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _cityCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Kota / Lokasi',
                        hintText: 'mis. Jakarta',
                        prefixIcon: Icon(Icons.location_on_outlined, size: 20),
                        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _clockCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Waktu / Jam',
                        hintText: '23:15',
                        prefixIcon: Icon(Icons.access_time_rounded, size: 20),
                        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _dateCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Tanggal',
                        hintText: 'Sabtu, 4 Nov',
                        prefixIcon: Icon(Icons.calendar_today_rounded, size: 20),
                        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _weatherTempCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Suhu',
                        hintText: '24°',
                        prefixIcon: Icon(Icons.thermostat_rounded, size: 20),
                        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _weatherCondCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Cuaca',
                        hintText: 'Hujan Ringan',
                        prefixIcon: Icon(Icons.cloud_outlined, size: 20),
                        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _appearance,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Tema Layar',
                        prefixIcon: Icon(Icons.brightness_6_rounded, size: 20),
                        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                      ),
                      items: const [
                        DropdownMenuItem(
                            value: 'dark', child: Text('Dark Liquid Glass')),
                        DropdownMenuItem(
                            value: 'light', child: Text('Light Frosted Glass')),
                      ],
                      onChanged: (v) =>
                          setState(() => _appearance = v ?? 'dark'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _chatAppStyle,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Chat Utama',
                        prefixIcon: Icon(Icons.chat_bubble_outline_rounded, size: 20),
                        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                      ),
                      items: const [
                        DropdownMenuItem(
                            value: 'whatsapp', child: Text('WhatsApp')),
                        DropdownMenuItem(
                            value: 'line', child: Text('LINE')),
                        DropdownMenuItem(
                            value: 'kakaotalk', child: Text('KakaoTalk')),
                        DropdownMenuItem(
                            value: 'messages', child: Text('iMessage')),
                        DropdownMenuItem(
                            value: 'x', child: Text('𝕏 / Twitter')),
                      ],
                      onChanged: (v) =>
                          setState(() => _chatAppStyle = v ?? 'whatsapp'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _secondaryChatApp.isEmpty ? 'none' : _secondaryChatApp,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Chat Kedua',
                        prefixIcon: Icon(Icons.mark_chat_unread_rounded, size: 20),
                        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                      ),
                      items: const [
                        DropdownMenuItem(
                            value: 'none', child: Text('Tidak ada')),
                        DropdownMenuItem(
                            value: 'line', child: Text('LINE')),
                        DropdownMenuItem(
                            value: 'kakaotalk', child: Text('KakaoTalk')),
                        DropdownMenuItem(
                            value: 'whatsapp', child: Text('WhatsApp')),
                        DropdownMenuItem(
                            value: 'messages', child: Text('iMessage')),
                        DropdownMenuItem(
                            value: 'x', child: Text('𝕏 / Twitter')),
                      ],
                      onChanged: (v) =>
                          setState(() => _secondaryChatApp = (v == null || v == 'none') ? '' : v),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: tokens.surfaceAlt,
                        borderRadius: BorderRadius.circular(tokens.controlRadius),
                        border: Border.all(color: tokens.border),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                      child: SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: _allowReaderName,
                        title: const Text(
                          'Nama Pembaca',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                        subtitle: const Text(
                          '{{reader_name}} & {{name}}',
                          style: TextStyle(fontSize: 10.5),
                        ),
                        onChanged: (v) => setState(() => _allowReaderName = v),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _wallpaperCtrl,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'URL Wallpaper HP Kustom (Opsional)',
                  hintText: 'https://...',
                  prefixIcon: const Icon(Icons.wallpaper_rounded),
                  suffixIcon: IconButton(
                    tooltip: 'Unggah Wallpaper ke Cloud R2',
                    icon: const Icon(Icons.cloud_upload_outlined, size: 20),
                    onPressed: () async {
                      final url = await ImageService.pickAndUploadToR2();
                      if (url != null && mounted) {
                        setState(() => _wallpaperCtrl.text = url);
                      }
                    },
                  ),
                ),
              ),
              if (_wallpaperCtrl.text.trim().isNotEmpty) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.network(
                        ApiService.getImageUrl(_wallpaperCtrl.text.trim()),
                        width: 56,
                        height: 84,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Container(
                          width: 56,
                          height: 84,
                          color: Colors.black12,
                          alignment: Alignment.center,
                          child: const Icon(Icons.broken_image_outlined, size: 20),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Pratinjau Wallpaper Aktif',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 4),
                          TextButton.icon(
                            onPressed: () => setState(() => _wallpaperCtrl.clear()),
                            icon: const Icon(Icons.delete_outline, size: 16),
                            label: const Text('Hapus Wallpaper'),
                            style: TextButton.styleFrom(
                              foregroundColor: Colors.redAccent,
                              padding: EdgeInsets.zero,
                              visualDensity: VisualDensity.compact,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),
        const PopSectionTitle(
          title: '2. Teka-Teki Passcode Lockscreen',
          subtitle:
              'Kosongkan PIN jika ponsel tidak dikunci. Isi 4 digit angka untuk memberi tantangan ke pembaca.',
        ),
        const SizedBox(height: 12),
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
                  hintText: 'mis. 0411 (Kosongkan jika tanpa PIN)',
                  prefixIcon: Icon(Icons.pin_outlined),
                ),
              ),
              const SizedBox(height: 8),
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
        const SizedBox(height: 20),
        const PopSectionTitle(
          title: '3. Susunan Ikon Aplikasi iOS 26 Asli',
          subtitle:
              'Atur aplikasi mana yang Aktif, Dikunci PIN (Locked), atau Disembunyikan dari Homescreen',
        ),
        const SizedBox(height: 12),
        PopPanel(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          borderRadius: tokens.cardRadius,
          shadowOffset: const Offset(2, 2),
          backgroundColor: tokens.surface,
          child: Column(
            children: [
              for (final item in appItems)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      IosRealAppIcon(
                        // Kunci ikon (item.$1), bukan id server (item.$3):
                        // resolver ikon mengenal 'x'/'safari', sedangkan server
                        // memakai 'social'/'browser'. Memakai $3 membuat ikon X
                        // jatuh ke default messages.png saat kontrak termuat.
                        appKey: item.$1 == 'messages' ? _chatAppStyle : item.$1,
                        size: 38,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.$2,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              _appStatus[item.$1] == 'hidden'
                                  ? 'Disembunyikan dari Homescreen'
                                  : _appStatus[item.$1] == 'locked'
                                      ? 'Dikunci PIN (Butuh Passcode)'
                                      : 'Aktif di Homescreen',
                              style: TextStyle(
                                fontSize: 11,
                                color: tokens.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      SegmentedButton<String>(
                        style: const ButtonStyle(
                          visualDensity: VisualDensity.compact,
                        ),
                        segments: const [
                          ButtonSegment(
                              value: 'active',
                              label: Text('Aktif',
                                  style: TextStyle(fontSize: 10))),
                          ButtonSegment(
                              value: 'locked',
                              label:
                                  Text('PIN', style: TextStyle(fontSize: 10))),
                          ButtonSegment(
                              value: 'hidden',
                              label:
                                  Text('Hide', style: TextStyle(fontSize: 10))),
                        ],
                        selected: {_appStatus[item.$1] ?? 'active'},
                        onSelectionChanged: item.$1 == 'messages'
                            ? null
                            : (vals) {
                                setState(() {
                                  _appStatus[item.$1] = vals.first;
                                });
                              },
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  // ─── TAB 2: KARAKTER CERITA ───
  Widget _buildTab2Characters(AppThemeTokens tokens) {
    final nameCtrl = TextEditingController();
    final handleCtrl = TextEditingController();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const PopSectionTitle(
          title: 'Daftar Karakter & Kontak HP',
          subtitle:
              'Karakter di sini muncul sebagai pilihan 1-Tap Speaker saat kamu menulis chat, telepon, atau tweet X',
        ),
        const SizedBox(height: 12),
        PopPanel(
          padding: const EdgeInsets.all(14),
          borderRadius: tokens.cardRadius,
          shadowOffset: const Offset(2, 2),
          backgroundColor: tokens.surface,
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Nama Karakter (mis. Saka)',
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
              const SizedBox(height: 12),
              PopButton(
                label: '+ Tambah Karakter ke Studio',
                icon: Icons.person_add_alt_1_rounded,
                isPrimary: true,
                onPressed: () {
                  final n = nameCtrl.text.trim();
                  if (n.isEmpty) return;
                  final h = handleCtrl.text.trim().isEmpty
                      ? n.toLowerCase().replaceAll(' ', '_')
                      : handleCtrl.text.trim();
                  setState(() {
                    _characters.add({
                      'name': n,
                      'handle': h,
                      'role': 'contact',
                    });
                    _quickSender = n;
                  });
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        for (int i = 0; i < _characters.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: PopPanel(
              padding: const EdgeInsets.all(12),
              borderRadius: tokens.cardRadius,
              shadowOffset: const Offset(2, 2),
              backgroundColor: tokens.surface,
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: tokens.accent.withValues(alpha: 0.18),
                    child: Text(
                      (_characters[i]['name'] ?? 'K')
                          .toString()
                          .substring(0, 1)
                          .toUpperCase(),
                      style: TextStyle(
                        color: tokens.accent,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          (_characters[i]['name'] ?? '').toString(),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                          ),
                        ),
                        Text(
                          '@${_characters[i]['handle'] ?? 'user'}',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: tokens.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ChoiceChip(
                    label: Text(
                      _characters[i]['role'] == 'owner'
                          ? 'Pemilik HP (Kanan)'
                          : 'Lawan Bicara (Kiri)',
                      style: const TextStyle(fontSize: 10.5),
                    ),
                    selected: _characters[i]['role'] == 'owner',
                    onSelected: (v) {
                      setState(() {
                        _characters[i]['role'] = v ? 'owner' : 'contact';
                        if (v) {
                          _ownerCtrl.text =
                              (_characters[i]['name'] ?? '').toString();
                        }
                      });
                    },
                  ),
                  if (_characters.length > 1)
                    IconButton(
                      icon: const Icon(Icons.delete_outline,
                          color: Colors.red, size: 19),
                      onPressed: () =>
                          setState(() => _characters.removeAt(i)),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  // ─── TAB 3: TULIS CERITA (REORDERABLE SCENE LIST + STORY MAP + QUICK COMPOSER) ───
  Widget _buildTab3StorySequencer(AppThemeTokens tokens) {
    final currentCp =
        _checkpoints[_selectedCheckpointIdx.clamp(0, _checkpoints.length - 1)];
    final scenes = (currentCp['scenes'] as List).cast<Map<String, dynamic>>();

    return Column(
      children: [
        // Top Bar: Checkpoint Selector + View Mode Toggle (List vs Story Map)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          color: tokens.surfaceSecondary,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      ChoiceChip(
                        label: const Text('Daftar Adegan',
                            style: TextStyle(fontSize: 11)),
                        selected: !_isStoryMapMode,
                        onSelected: (_) =>
                            setState(() => _isStoryMapMode = false),
                      ),
                      const SizedBox(width: 6),
                      ChoiceChip(
                        label: const Text('Story Map (Alur)',
                            style: TextStyle(fontSize: 11)),
                        selected: _isStoryMapMode,
                        onSelected: (_) =>
                            setState(() => _isStoryMapMode = true),
                      ),
                    ],
                  ),
                  GestureDetector(
                    onTap: () {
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

        // Quick Action Adder Chips
        if (!_isStoryMapMode)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ActionChip(
                    avatar: const Icon(Icons.chat_bubble_outline, size: 14),
                    label: const Text('+ Chat Detail',
                        style: TextStyle(fontSize: 11)),
                    onPressed: () => _addSceneDialog('chat', scenes),
                  ),
                  const SizedBox(width: 6),
                  ActionChip(
                    avatar: const Icon(Icons.phone_in_talk_outlined, size: 14),
                    label: const Text('+ Telepon Masuk',
                        style: TextStyle(fontSize: 11)),
                    onPressed: () => _addSceneDialog('call', scenes),
                  ),
                  const SizedBox(width: 6),
                  ActionChip(
                    avatar: const Icon(Icons.lock_open_rounded, size: 14),
                    label: const Text('+ Buka Kunci Notes',
                        style: TextStyle(fontSize: 11)),
                    onPressed: () => _addSceneDialog('note_unlock', scenes),
                  ),
                  const SizedBox(width: 6),
                  ActionChip(
                    avatar: const Icon(Icons.share_rounded, size: 14),
                    label: const Text('+ Post di 𝕏',
                        style: TextStyle(fontSize: 11)),
                    onPressed: () => _addSceneDialog('post_on_x', scenes),
                  ),
                  const SizedBox(width: 6),
                  ActionChip(
                    avatar: const Icon(Icons.account_balance_wallet_rounded, size: 14),
                    label: const Text('+ Transfer Bank',
                        style: TextStyle(fontSize: 11)),
                    onPressed: () => _addSceneDialog('bank', scenes),
                  ),
                  const SizedBox(width: 6),
                  ActionChip(
                    avatar: const Icon(Icons.call_split_rounded, size: 14),
                    label: const Text('+ Pilihan Balasan',
                        style: TextStyle(fontSize: 11)),
                    onPressed: () => _addSceneDialog('reply_choices', scenes),
                  ),
                  const SizedBox(width: 6),
                  ActionChip(
                    avatar: const Icon(Icons.play_circle_fill_rounded, size: 14),
                    label: const Text('+ YouTube',
                        style: TextStyle(fontSize: 11)),
                    onPressed: () => _addSceneDialog('youtube', scenes),
                  ),
                  const SizedBox(width: 6),
                  ActionChip(
                    avatar: const Icon(Icons.shopping_bag_rounded, size: 14),
                    label: const Text('+ Shopee',
                        style: TextStyle(fontSize: 11)),
                    onPressed: () => _addSceneDialog('shopee', scenes),
                  ),
                  const SizedBox(width: 6),
                  ActionChip(
                    avatar: const Icon(Icons.power_settings_new_rounded, size: 14),
                    label: const Text('+ Ending Hitam',
                        style: TextStyle(fontSize: 11)),
                    onPressed: () => _addSceneDialog('ending', scenes),
                  ),
                ],
              ),
            ),
          ),

        // Main Area: Story Map OR Reorderable Scene List with Jump-to-Position #X
        Expanded(
          child: _isStoryMapMode
              ? _buildStoryMapView(tokens)
              : scenes.isEmpty
                  ? Center(
                      child: Text(
                        'Belum ada adegan di checkpoint ini.\nKetik pesan di kolom bawah untuk langsung mulai!',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 12.5, color: tokens.textSecondary),
                      ),
                    )
                  : ReorderableListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      itemCount: scenes.length,
                      onReorder: (oldIndex, newIndex) {
                        setState(() {
                          if (newIndex > oldIndex) newIndex -= 1;
                          final moved = scenes.removeAt(oldIndex);
                          scenes.insert(newIndex, moved);
                        });
                      },
                      itemBuilder: (context, i) {
                        final s = scenes[i];
                        final rawType =
                            (s['type'] ?? 'chat').toString().toLowerCase();
                        final type = rawType.toUpperCase();
                        final sender =
                            (s['sender'] ?? s['caller'] ?? '').toString();
                        final text =
                            (s['text'] ?? s['transcript'] ?? '').toString();
                        final isRight = s['side'] == 'right';

                        return Column(
                          key: ValueKey('scene_${_selectedCheckpointIdx}_$i'),
                          children: [
                            PopPanel(
                              onTap: () => _addSceneDialog(
                                rawType,
                                scenes,
                                editIndex: i,
                                existing: s,
                              ),
                              padding: const EdgeInsets.all(10),
                              borderRadius: tokens.cardRadius,
                              shadowOffset: const Offset(2, 2),
                              backgroundColor: tokens.surface,
                              child: Row(
                                children: [
                                  // Drag Handle
                                  ReorderableDragStartListener(
                                    index: i,
                                    child: Padding(
                                      padding: const EdgeInsets.only(right: 6),
                                      child: Icon(
                                        Icons.drag_indicator_rounded,
                                        size: 18,
                                        color: tokens.textSecondary,
                                      ),
                                    ),
                                  ),
                                  // Clickable #X Badge to Jump to Any Position
                                  GestureDetector(
                                    onTap: () => _moveSceneToPositionDialog(
                                        scenes, i, tokens),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: tokens.accent
                                            .withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                            color: tokens.accent, width: 1),
                                      ),
                                      child: Text(
                                        '#${i + 1}',
                                        style: TextStyle(
                                          fontFamily: tokens.displayFamily,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w900,
                                          color: tokens.accent,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  PopTag(
                                    label: type,
                                    isAccent: type == 'CALL' ||
                                        type == 'NOTE_UNLOCK',
                                    fontSize: 8.5,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        if (sender.isNotEmpty &&
                                            rawType != 'ending')
                                          Text(
                                            '$sender ${isRight ? "(POV Kanan)" : "(Kiri)"}',
                                            style: TextStyle(
                                              fontFamily: tokens.displayFamily,
                                              fontWeight: FontWeight.w800,
                                              fontSize: 11.5,
                                              color: isRight
                                                  ? tokens.accent
                                                  : tokens.textPrimary,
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
                                  // Up / Down / Delete
                                  if (i > 0)
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      tooltip: 'Geser ke Atas',
                                      icon: const Icon(
                                        Icons.keyboard_arrow_up_rounded,
                                        size: 19,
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
                                      visualDensity: VisualDensity.compact,
                                      tooltip: 'Geser ke Bawah',
                                      icon: const Icon(
                                        Icons.keyboard_arrow_down_rounded,
                                        size: 19,
                                      ),
                                      onPressed: () {
                                        setState(() {
                                          final item = scenes.removeAt(i);
                                          scenes.insert(i + 1, item);
                                        });
                                      },
                                    ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    tooltip: 'Hapus Adegan',
                                    icon: const Icon(Icons.delete_outline,
                                        size: 17, color: Colors.red),
                                    onPressed: () =>
                                        setState(() => scenes.removeAt(i)),
                                  ),
                                ],
                              ),
                            ),
                            // Inline "+ Sisipkan Adegan di Sini" button between scenes
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 3),
                              child: InkWell(
                                onTap: () => _addSceneDialog(
                                  'chat',
                                  scenes,
                                  insertAtIndex: i + 1,
                                ),
                                borderRadius: BorderRadius.circular(8),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 2),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.add_circle_outline_rounded,
                                          size: 13,
                                          color: tokens.textSecondary),
                                      const SizedBox(width: 4),
                                      Text(
                                        'Sisipkan adegan di urutan #${i + 2}',
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: tokens.textSecondary,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
        ),

        // Bottom 1-Tap Quick Speaker & Chat Composer Bar
        if (!_isStoryMapMode)
          Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
            decoration: BoxDecoration(
              color: tokens.surfaceSecondary,
              border: Border(top: BorderSide(color: tokens.border)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      const Text(
                        'Speaker: ',
                        style: TextStyle(
                            fontSize: 11, fontWeight: FontWeight.w700),
                      ),
                      for (final c in _characters)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            visualDensity: VisualDensity.compact,
                            label: Text(
                              '${c['name']} ${c['role'] == 'owner' ? "(POV)" : ""}',
                              style: const TextStyle(fontSize: 11),
                            ),
                            selected: _quickSender == c['name'],
                            onSelected: (_) {
                              setState(() {
                                _quickSender = (c['name'] ?? 'Ares').toString();
                                _quickIsOwnerPov = c['role'] == 'owner';
                              });
                            },
                          ),
                        ),
                      FilterChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          _quickIsOwnerPov ? 'Kanan (POV)' : 'Kiri',
                          style: const TextStyle(fontSize: 10.5),
                        ),
                        selected: _quickIsOwnerPov,
                        onSelected: (v) =>
                            setState(() => _quickIsOwnerPov = v),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _quickTextCtrl,
                        decoration: InputDecoration(
                          hintText:
                              'Ketik chat cepat sebagai $_quickSender lalu tekan Kirim...',
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                        ),
                        onSubmitted: (_) => _sendQuickChat(scenes),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: () => _sendQuickChat(scenes),
                      icon: const Icon(Icons.send_rounded, size: 15),
                      label: const Text('Kirim'),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }

  void _sendQuickChat(List<Map<String, dynamic>> scenes) {
    final txt = _quickTextCtrl.text.trim();
    if (txt.isEmpty) return;
    setState(() {
      scenes.add({
        'type': 'chat',
        'sender': _quickSender,
        'caller': _quickSender,
        'side': _quickIsOwnerPov ? 'right' : 'left',
        'text': txt,
      });
      _quickTextCtrl.clear();
    });
  }

  void _moveSceneToPositionDialog(
    List<Map<String, dynamic>> scenes,
    int currentIndex,
    AppThemeTokens tokens,
  ) {
    final posCtrl = TextEditingController(text: '${currentIndex + 1}');
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Pindahkan Adegan #${currentIndex + 1}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Masukkan nomor urutan tujuan (1 sampai ${scenes.length}):',
              style: const TextStyle(fontSize: 12.5),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: posCtrl,
              keyboardType: TextInputType.number,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Pindah ke urutan nomor',
                prefixIcon: Icon(Icons.swap_vert_rounded),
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
              final targetOneBased = int.tryParse(posCtrl.text.trim());
              if (targetOneBased != null && scenes.isNotEmpty) {
                final targetIdx =
                    (targetOneBased - 1).clamp(0, scenes.length - 1);
                setState(() {
                  final item = scenes.removeAt(currentIndex);
                  scenes.insert(targetIdx, item);
                });
              }
              Navigator.pop(ctx);
            },
            child: const Text('Pindahkan'),
          ),
        ],
      ),
    );
  }

  Widget _buildStoryMapView(AppThemeTokens tokens) {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _checkpoints.length,
      itemBuilder: (context, idx) {
        final cp = _checkpoints[idx];
        final scList = (cp['scenes'] as List?) ?? [];
        final callCount = scList.where((s) => s['type'] == 'call').length;
        final unlockCount =
            scList.where((s) => s['type'] == 'note_unlock').length;

        return Column(
          children: [
            PopPanel(
              onTap: () {
                setState(() {
                  _selectedCheckpointIdx = idx;
                  _isStoryMapMode = false;
                });
              },
              padding: const EdgeInsets.all(14),
              borderRadius: tokens.cardRadius,
              shadowOffset: const Offset(2, 2),
              backgroundColor: tokens.surface,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      PopTag(
                        label: 'NODE CHECKPOINT #${idx + 1}',
                        isAccent: true,
                        fontSize: 9.5,
                      ),
                      TextButton.icon(
                        onPressed: () {
                          setState(() {
                            _selectedCheckpointIdx = idx;
                            _isTestRigActive = true;
                          });
                        },
                        icon: const Icon(Icons.play_circle_outline, size: 16),
                        label: const Text('Preview di HP',
                            style: TextStyle(fontSize: 11.5)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    (cp['title'] ?? 'Checkpoint ${idx + 1}').toString(),
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    children: [
                      Chip(
                        visualDensity: VisualDensity.compact,
                        label: Text('${scList.length} Adegan Chat',
                            style: const TextStyle(fontSize: 11)),
                      ),
                      if (callCount > 0)
                        Chip(
                          visualDensity: VisualDensity.compact,
                          label: Text('$callCount Telepon Masuk',
                              style: const TextStyle(fontSize: 11)),
                        ),
                      if (unlockCount > 0)
                        Chip(
                          visualDensity: VisualDensity.compact,
                          label: Text('$unlockCount Buka Notes',
                              style: const TextStyle(fontSize: 11)),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (idx < _checkpoints.length - 1)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Icon(Icons.arrow_downward_rounded,
                    color: tokens.accent, size: 22),
              ),
          ],
        );
      },
    );
  }

  // ─── TAB 4: KONTEN APLIKASI (IG, X, NOTES, PHOTOS) ───
  Widget _buildTab4Apps(AppThemeTokens tokens) {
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
            leading: const IosRealAppIcon(appKey: 'instagram', size: 34),
            title: Text(
                '@${_instaPosts[i]['handle'] ?? _instaPosts[i]['username'] ?? 'karakter'}'),
            subtitle: Text((_instaPosts[i]['caption'] ?? '').toString()),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline, color: Colors.red),
              onPressed: () => setState(() => _instaPosts.removeAt(i)),
            ),
          ),
        const Divider(height: 28),

        // X / Twitter
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Expanded(
              child: PopSectionTitle(
                title: 'Timeline X / Twitter Karakter',
                subtitle: 'Cuitan atau thread yang tampil di aplikasi X di HP',
              ),
            ),
            IconButton(
              icon: Icon(Icons.add_circle_rounded, color: tokens.accent),
              onPressed: () => _addXPostDialog(tokens),
            ),
          ],
        ),
        for (int i = 0; i < _xPosts.length; i++)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const IosRealAppIcon(appKey: 'x', size: 34),
            title: Text(
                '${_xPosts[i]['name'] ?? 'Karakter'} (@${_xPosts[i]['handle'] ?? 'user'})'),
            subtitle: Text((_xPosts[i]['text'] ?? '').toString()),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline, color: Colors.red),
              onPressed: () => setState(() => _xPosts.removeAt(i)),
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
            leading: const IosRealAppIcon(appKey: 'notes', size: 34),
            title: Text((_notes[i]['title'] ?? '').toString()),
            subtitle: Text(
              (_notes[i]['body'] ?? _notes[i]['content'] ?? '').toString(),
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
            leading: const IosRealAppIcon(appKey: 'photos', size: 34),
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

  void _addXPostDialog(AppThemeTokens tokens) {
    final nameCtrl = TextEditingController(text: _quickSender);
    final handleCtrl = TextEditingController(text: 'ares_pratama');
    final textCtrl = TextEditingController();

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tambah Postingan X / Twitter'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nama Tampilan',
                  contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: handleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Username @handle',
                  contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: textCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Isi Cuitan / Tweet',
                  contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          FilledButton(
            onPressed: () {
              setState(() {
                _xPosts.add({
                  'name': nameCtrl.text.trim(),
                  'handle': handleCtrl.text.trim(),
                  'text': textCtrl.text.trim(),
                  'time': 'Baru saja',
                  'likes': 142,
                  'retweets': 28,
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

  void _addPhotoDialog(AppThemeTokens tokens) {
    final urlCtrl = TextEditingController();
    final capCtrl = TextEditingController();

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tambah Foto ke Galeri'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: urlCtrl,
                decoration: InputDecoration(
                  labelText: 'URL Gambar Foto (Cloudflare R2)',
                  hintText: 'https://...',
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
              const SizedBox(height: 14),
              TextField(
                controller: capCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Keterangan / Tanggal Foto',
                  contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
              ),
            ],
          ),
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
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: handleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Username @handle',
                  contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: urlCtrl,
                decoration: InputDecoration(
                  labelText: 'URL Foto (Cloudflare R2)',
                  hintText: 'https://...',
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
              const SizedBox(height: 14),
              TextField(
                controller: capCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Caption',
                  contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
              ),
            ],
          ),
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
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Judul Catatan',
                    contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: bodyCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Isi Catatan',
                    contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  ),
                ),
                const SizedBox(height: 10),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: locked,
                  title: const Text('Kunci sampai adegan tertentu',
                      style: TextStyle(fontSize: 12.5)),
                  onChanged: (v) => setModal(() => locked = v ?? false),
                ),
              ],
            ),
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

  void _addSceneDialog(
    String type,
    List<Map<String, dynamic>> targetScenes, {
    int? editIndex,
    int? insertAtIndex,
    Map<String, dynamic>? existing,
  }) {
    final isEditing = editIndex != null;
    final senderCtrl = TextEditingController(
      text: (existing?['sender'] ?? existing?['caller'] ?? _quickSender)
          .toString(),
    );
    final textCtrl = TextEditingController(
      text: (existing?['text'] ?? existing?['transcript'] ?? existing?['post_text'] ?? '').toString(),
    );
    final audioCtrl = TextEditingController(
      text: (existing?['audio_url'] ?? '').toString(),
    );
    final noteIdCtrl = TextEditingController(
      text: (existing?['note_id'] ?? '1').toString(),
    );
    final atmosphereCtrl = TextEditingController(
      text: (existing?['atmosphere'] is Map
              ? existing!['atmosphere']['transition_text'] ?? ''
              : '')
          .toString(),
    );
    final draftsCtrl = TextEditingController(
      text: (existing?['drafts'] is List
              ? (existing!['drafts'] as List).join(', ')
              : '')
          .toString(),
    );
    String appSelected = (existing?['app'] ?? _chatAppStyle).toString();
    final existingOptions = existing?['options'] is List
        ? (existing!['options'] as List).join(', ')
        : (existing?['choices'] is List
            ? (existing!['choices'] as List)
                .map((c) => c is Map ? (c['text'] ?? '') : c.toString())
                .join(', ')
            : '');
    final optionsCtrl = TextEditingController(text: existingOptions);
    bool isRightSide = existing != null
        ? (existing['side'] == 'right' || existing['is_me'] == true)
        : _quickIsOwnerPov;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => AlertDialog(
          title: Text(
            isEditing
                ? 'Edit Adegan #${editIndex + 1} (${type.toUpperCase()})'
                : insertAtIndex != null
                    ? 'Sisipkan Adegan di Urutan #${insertAtIndex + 1}'
                    : type == 'call'
                        ? 'Tambah Panggilan Telepon'
                        : type == 'note_unlock'
                            ? 'Buka Kunci Catatan Notes'
                            : type == 'ending'
                                ? 'Tambah Ending Layar Hitam'
                                : type == 'post_on_x'
                                    ? 'Tambah Postingan di 𝕏'
                                    : type == 'bank'
                                        ? 'Tambah Transfer AltBank'
                                        : type == 'reply_choices'
                                            ? 'Tambah Pilihan Cabang'
                                            : type == 'youtube'
                                                ? 'Tambah Simulasi YouTube'
                                                : type == 'shopee'
                                                    ? 'Tambah Notifikasi Shopee'
                                                    : 'Tambah Pesan Chat',
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (type == 'chat' || type == 'call' || type == 'post_on_x' || type == 'bank')
                  TextField(
                    controller: senderCtrl,
                    decoration: InputDecoration(
                      labelText: type == 'call'
                          ? 'Nama Penelepon'
                          : type == 'bank'
                              ? 'Nama Penerima Transfer'
                              : type == 'post_on_x'
                                  ? 'Nama Penulis Tweet'
                                  : 'Nama Pengirim',
                    ),
                  ),
                if (type == 'chat') ...[
                  DropdownButtonFormField<String>(
                    initialValue: appSelected,
                    decoration: const InputDecoration(labelText: 'Aplikasi Chat untuk Adegan ini'),
                    items: const [
                      DropdownMenuItem(value: 'whatsapp', child: Text('WhatsApp (Otentik Doodle)')),
                      DropdownMenuItem(value: 'line', child: Text('LINE (Steel-Blue & Hijau)')),
                      DropdownMenuItem(value: 'kakaotalk', child: Text('KakaoTalk (Soft Blue & Kuning)')),
                      DropdownMenuItem(value: 'messages', child: Text('iMessage (Clean iOS)')),
                      DropdownMenuItem(value: 'x', child: Text('𝕏 Direct Message')),
                    ],
                    onChanged: (v) => setModal(() => appSelected = v ?? 'whatsapp'),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: isRightSide,
                    title: const Text('Pesan dari POV pemilik HP (Kanan)',
                        style: TextStyle(fontSize: 12.5)),
                    onChanged: (v) => setModal(() => isRightSide = v),
                  ),
                ],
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
                                : type == 'bank'
                                    ? 'Nominal Transfer (mis. Rp 1.500.000)'
                                    : type == 'post_on_x'
                                        ? 'Isi Tweet di 𝕏'
                                        : 'Isi Pesan Chat',
                  ),
                ),
                if (type == 'chat' || type == 'reply_choices') ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: optionsCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Pilihan Balasan Pembaca (Opsional)',
                      hintText: 'Pisahkan dengan koma, mis. Hubungi Polisi, Lari',
                    ),
                  ),
                ],
                if (type == 'chat') ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: draftsCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Draf Ragu Dihapus (Type-and-Erase)',
                      hintText: 'Pesan yang sempat diketik lalu dihapus',
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                TextField(
                  controller: atmosphereCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Atmosphere Transisi Kartu (Opsional)',
                    hintText: 'mis. 23:45 · Stasiun Sudirman',
                  ),
                ),
                if (type == 'call') ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: audioCtrl,
                    decoration: const InputDecoration(
                      labelText: 'URL Audio Suara (Opsional)',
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
                final draftsList = draftsCtrl.text
                    .split(',')
                    .map((e) => e.trim())
                    .where((e) => e.isNotEmpty)
                    .toList();

                final newScene = <String, dynamic>{
                  'type': type,
                  'sender': senderCtrl.text.trim(),
                  'caller': senderCtrl.text.trim(),
                  'app': appSelected,
                  'side': isRightSide ? 'right' : 'left',
                  'text': textCtrl.text.trim().isEmpty && type == 'note_unlock'
                      ? 'Catatan rahasia #${noteIdCtrl.text.trim()} telah terbuka di Notes.'
                      : textCtrl.text.trim(),
                  'transcript': textCtrl.text.trim(),
                  if (type == 'post_on_x') 'post_text': textCtrl.text.trim(),
                  if (type == 'bank') 'contact': senderCtrl.text.trim(),
                  if (type == 'note_unlock')
                    'note_id': noteIdCtrl.text.trim().isEmpty
                        ? '1'
                        : noteIdCtrl.text.trim(),
                  if (opts.isNotEmpty) 'options': opts,
                  if (opts.isNotEmpty)
                    'choices': opts.map((o) => {'text': o}).toList(),
                  if (draftsList.isNotEmpty) 'drafts': draftsList,
                  if (atmosphereCtrl.text.trim().isNotEmpty)
                    'atmosphere': {
                      'transition_text': atmosphereCtrl.text.trim(),
                      'sound_effect': 'ping',
                    },
                  if (audioCtrl.text.trim().isNotEmpty)
                    'audio_url': audioCtrl.text.trim(),
                };
                setState(() {
                  if (isEditing) {
                    targetScenes[editIndex] = newScene;
                  } else if (insertAtIndex != null) {
                    targetScenes.insert(
                        insertAtIndex.clamp(0, targetScenes.length), newScene);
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

  // ─── TAB 5: COBA SEBAGAI PEMBACA & TERBITKAN ───
  Widget _buildTab5Publish(AppThemeTokens tokens) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const PopSectionTitle(
          title: '5. Pratinjau Pembaca & Terbitkan',
          subtitle:
              'Uji simulasi ponsel secara langsung atau atur revisi dan terbitkan episode.',
        ),
        const SizedBox(height: 12),
        PopPanel(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Langkah Wizard Studio',
                style: TextStyle(
                  fontFamily: tokens.displayFamily,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: tokens.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (int i = 0; i < kModernStudioSteps.length; i++)
                    ActionChip(
                      label: Text('${i + 1}. ${kModernStudioSteps[i]}'),
                      onPressed: () {
                        if (i == 3) {
                          setState(() => _isTestRigActive = true);
                        } else if (i == 4) {
                          _tabController.animateTo(4);
                        } else {
                          _tabController.animateTo(i);
                        }
                      },
                    ),
                ],
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _slugCtrl,
                decoration: const InputDecoration(
                  labelText: 'Alamat publik (slug opsional)',
                  hintText: 'contoh: malam-di-jakarta',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _revisionCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Nomor revisi struktur cerita',
                  hintText: '1',
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: PopButton(
                      label: 'Coba sebagai pembaca',
                      icon: Icons.phone_iphone_rounded,
                      isPrimary: false,
                      onPressed: () => setState(() => _isTestRigActive = true),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: PopButton(
                      label: 'Terbitkan Sekarang',
                      icon: Icons.publish_rounded,
                      isPrimary: true,
                      isLoading: _isSaving,
                      onPressed: _isSaving ? null : _publishEpisode,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
