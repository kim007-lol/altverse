import 'package:flutter/material.dart';

import '../../../core/l10n/app_strings.dart';
import 'classic_fase6_logic.dart';
import 'classic_studio_logic.dart';

class ClassicProfilPovView extends StatefulWidget {
  const ClassicProfilPovView({
    super.key,
    required this.characters,
    required this.onSaveCharacter,
    required this.onDeleteCharacter,
    required this.onPickAvatar,
    this.chatSlideCount = 0,
    this.onSyncAllChatsToPov,
    this.defaultWaWallpaperUrl = '',
    this.onPickDefaultWaWallpaper,
    this.onClearDefaultWaWallpaper,
    this.onOpenUnifiedCastImport,
  });

  final List<ClassicCastMember> characters;
  final Future<void> Function(ClassicCastMember member, bool isNew)
      onSaveCharacter;
  final Future<void> Function(String charKey) onDeleteCharacter;
  final Future<String?> Function() onPickAvatar;
  final int chatSlideCount;
  final Future<void> Function(String povCharKey, String? primaryPartnerKey)?
      onSyncAllChatsToPov;
  final String defaultWaWallpaperUrl;
  final Future<void> Function()? onPickDefaultWaWallpaper;
  final Future<void> Function()? onClearDefaultWaWallpaper;
  final VoidCallback? onOpenUnifiedCastImport;

  @override
  State<ClassicProfilPovView> createState() => _ClassicProfilPovViewState();
}

class _ClassicProfilPovViewState extends State<ClassicProfilPovView> {
  static const List<String> _avatarColors = [
    '#EA580C',
    '#E11D48',
    '#2563EB',
    '#059669',
    '#7C3AED',
    '#0891B2',
    '#CA8A04',
    '#475569',
  ];

  String _selectedKey = '__new__';
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _handleCtrl = TextEditingController();
  final TextEditingController _fullNameCtrl = TextEditingController();
  final Map<String, TextEditingController> _aliasCtrls = {};

  String _avatarUrl = '';
  String _avatarColor = '#EA580C';
  String _gender = 'unspecified';
  String _defaultTheme = 'auto';
  bool _isProtagonist = false;
  bool _saving = false;
  bool _uploading = false;
  String _syncPovKey = '';
  String _syncPartnerKey = '';
  bool _syncingPov = false;
  bool _updatingWaWallpaper = false;

  ClassicCastMember? get _selectedChar {
    for (final c in widget.characters) {
      if (c.charKey == _selectedKey) return c;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    if (widget.characters.isNotEmpty) {
      _loadFromMember(widget.characters.first);
      _initSyncSelectors();
    }
  }

  void _initSyncSelectors() {
    if (widget.characters.isEmpty) {
      _syncPovKey = '';
      _syncPartnerKey = '';
      return;
    }
    final validKeys = widget.characters.map((c) => c.charKey).toSet();
    if (!validKeys.contains(_syncPovKey)) {
      final protag = widget.characters
          .where((c) => c.isProtagonist)
          .firstOrNull;
      _syncPovKey = protag?.charKey ?? widget.characters.first.charKey;
    }
    if (_syncPartnerKey.isNotEmpty &&
        (!validKeys.contains(_syncPartnerKey) ||
            _syncPartnerKey == _syncPovKey)) {
      _syncPartnerKey = '';
    }
  }

  @override
  void didUpdateWidget(covariant ClassicProfilPovView oldWidget) {
    super.didUpdateWidget(oldWidget);
    _initSyncSelectors();
    if (_selectedKey != '__new__' && _selectedChar == null) {
      if (widget.characters.isNotEmpty) {
        _loadFromMember(widget.characters.first);
      } else {
        _startNew();
      }
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _handleCtrl.dispose();
    _fullNameCtrl.dispose();
    for (final c in _aliasCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _syncAliasControllers(Map<String, String> aliases) {
    for (final c in _aliasCtrls.values) {
      c.dispose();
    }
    _aliasCtrls.clear();
    for (final other in widget.characters) {
      if (other.charKey == _selectedKey) continue;
      _aliasCtrls[other.charKey] = TextEditingController(
        text: aliases[other.charKey] ?? '',
      );
    }
  }

  void _loadFromMember(ClassicCastMember m) {
    _selectedKey = m.charKey;
    _nameCtrl.text = m.displayName;
    _handleCtrl.text = m.handle;
    _fullNameCtrl.text = m.fullName;
    _avatarUrl = m.avatarUrl;
    _avatarColor = m.avatarColor;
    _gender = m.gender;
    _defaultTheme = m.defaultTheme;
    _isProtagonist = m.isProtagonist;
    _syncAliasControllers(m.contactAliases);
  }

  void _startNew() {
    setState(() {
      _selectedKey = '__new__';
      _nameCtrl.clear();
      _handleCtrl.clear();
      _fullNameCtrl.clear();
      _avatarUrl = '';
      _avatarColor = _avatarColors[widget.characters.length % _avatarColors.length];
      _gender = 'unspecified';
      _defaultTheme = 'auto';
      _isProtagonist = widget.characters.isEmpty;
      _syncAliasControllers(const {});
    });
  }

  Color _parseColor(String hex) {
    final cleaned = hex.replaceFirst('#', '');
    if (cleaned.length == 6) {
      final v = int.tryParse('FF$cleaned', radix: 16);
      if (v != null) return Color(v);
    }
    return const Color(0xFFEA580C);
  }

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty || _saving) return;
    setState(() => _saving = true);
    try {
      final isNew = _selectedChar == null;
      final key = isNew
          ? ClassicStudioLogic.makeUid('c')
          : _selectedChar!.charKey;
      final aliases = <String, String>{};
      for (final entry in _aliasCtrls.entries) {
        final v = entry.value.text.trim();
        if (v.isNotEmpty) aliases[entry.key] = v;
      }
      final rawHandle = _handleCtrl.text.trim().replaceFirst(RegExp(r'^@'), '');
      final member = ClassicCastMember(
        charKey: key,
        displayName: name,
        fullName: _fullNameCtrl.text.trim(),
        handle: rawHandle.isNotEmpty
            ? rawHandle
            : name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9_]+'), '_'),
        avatarUrl: _avatarUrl,
        avatarColor: _avatarColor,
        roleColor: _avatarColor,
        verifiedTier: _selectedChar?.verifiedTier ?? 'none',
        roleTag: _selectedChar?.roleTag ?? '',
        isProtagonist: _isProtagonist,
        gender: _gender,
        defaultTheme: _defaultTheme,
        contactAliases: aliases,
      );
      await widget.onSaveCharacter(member, isNew);
      if (mounted) setState(() => _selectedKey = key);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final others = widget.characters
        .where((c) => c.charKey != _selectedChar?.charKey)
        .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 96),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.03),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      s.tr('Profile & POV', 'Profil & POV'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFD97706),
                      foregroundColor: Colors.white,
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: _startNew,
                    icon: const Icon(Icons.add, size: 16),
                    label: Text(s.tr('New Character', 'Tokoh Baru')),
                  ),
                ],
              ),
              if (widget.onOpenUnifiedCastImport != null) ...[
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    key: const Key('classic_import_unified_cast_btn'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFFCD34D),
                      side: const BorderSide(color: Color(0x66F59E0B)),
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: widget.onOpenUnifiedCastImport,
                    icon: const Icon(Icons.group_add_rounded, size: 18),
                    label: Text(
                      s.tr(
                        'Import Cast from Universe / Series',
                        'Ambil Tokoh dari Universe / Seri Lain',
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 6),
              Text(
                s.tr(
                  'The POV character becomes "me" (right bubble) in chats. Avatar, username, and contact names are applied automatically across slides.',
                  'Tokoh POV jadi "aku" (bubble kanan) di chat. Foto, username, dan nama kontak otomatis dipakai di slide.',
                ),
                style: const TextStyle(
                  color: Colors.white60,
                  fontSize: 12,
                  height: 1.35,
                ),
              ),
              if (widget.characters.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final ch in widget.characters)
                      ChoiceChip(
                        avatar: CircleAvatar(
                          backgroundColor: _parseColor(ch.avatarColor),
                          backgroundImage: ch.avatarUrl.isNotEmpty
                              ? NetworkImage(
                                  ClassicFase6Logic.resolveDisplayMediaUrl(
                                    ch.avatarUrl,
                                  ),
                                )
                              : null,
                          child: ch.avatarUrl.isEmpty
                              ? Text(
                                  ch.displayName.isEmpty
                                      ? '?'
                                      : ch.displayName[0].toUpperCase(),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                  ),
                                )
                              : null,
                        ),
                        label: Text(
                          ch.isProtagonist
                              ? '${ch.displayName} (POV)'
                              : ch.displayName,
                        ),
                        selected: ch.charKey == _selectedKey,
                        onSelected: (_) => setState(() => _loadFromMember(ch)),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        if (widget.onSyncAllChatsToPov != null &&
            widget.characters.isNotEmpty) ...[
          const SizedBox(height: 14),
          Container(
            key: const Key('classic_pov_episode_sync_card'),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF1A1E2A),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.swap_horiz_rounded,
                      color: Color(0xFFF59E0B),
                      size: 19,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        s.tr(
                          'Episode POV & Primary Partner',
                          'POV Episode & Lawan Bicara Utama',
                        ),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  s.tr(
                    'Switch POV across all chat slides in this episode without overwriting group chat names.',
                    'Sesuaikan posisi bubble kanan, tema HP, dan nama kontak di semua slide chat episode ini tanpa menimpa nama grup.',
                  ),
                  style: const TextStyle(
                    color: Colors.white60,
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: const Key('classic_pov_sync_selector'),
                  initialValue:
                      widget.characters.any((c) => c.charKey == _syncPovKey)
                      ? _syncPovKey
                      : widget.characters.first.charKey,
                  isExpanded: true,
                  dropdownColor: const Color(0xFF1C202B),
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: InputDecoration(
                    labelText: s.tr('Episode POV ("Me")', 'Tokoh POV ("Aku")'),
                    isDense: true,
                    border: const OutlineInputBorder(),
                  ),
                  items: [
                    for (final c in widget.characters)
                      DropdownMenuItem(
                        value: c.charKey,
                        child: Text(c.displayName),
                      ),
                  ],
                  onChanged: (val) {
                    if (val == null) return;
                    setState(() {
                      _syncPovKey = val;
                      if (_syncPartnerKey == val) _syncPartnerKey = '';
                    });
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  key: const Key('classic_partner_sync_selector'),
                  initialValue:
                      _syncPartnerKey.isEmpty ||
                          widget.characters.any(
                            (c) =>
                                c.charKey == _syncPartnerKey &&
                                c.charKey != _syncPovKey,
                          )
                      ? _syncPartnerKey
                      : '',
                  isExpanded: true,
                  dropdownColor: const Color(0xFF1C202B),
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: InputDecoration(
                    labelText: s.tr(
                      'Primary Chat Partner (Optional)',
                      'Lawan Bicara Utama (Opsional)',
                    ),
                    isDense: true,
                    border: const OutlineInputBorder(),
                  ),
                  items: [
                    DropdownMenuItem(
                      value: '',
                      child: Text(
                        s.tr('Automatic (keep existing)', 'Otomatis (sesuai slide)'),
                      ),
                    ),
                    for (final c in widget.characters)
                      if (c.charKey != _syncPovKey)
                        DropdownMenuItem(
                          value: c.charKey,
                          child: Text(c.displayName),
                        ),
                  ],
                  onChanged: (val) =>
                      setState(() => _syncPartnerKey = val ?? ''),
                ),
                const SizedBox(height: 10),
                Text(
                  s.tr(
                    'Will check ${widget.chatSlideCount} chat slide(s) in this episode.',
                    'Akan menyesuaikan ${widget.chatSlideCount} slide chat di episode ini.',
                  ),
                  style: const TextStyle(
                    color: Color(0xFFFCD34D),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    key: const Key('classic_sync_all_chats_pov_btn'),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFD97706),
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 48),
                    ),
                    onPressed: _syncingPov || widget.chatSlideCount == 0
                        ? null
                        : () async {
                            setState(() => _syncingPov = true);
                            try {
                              await widget.onSyncAllChatsToPov!(
                                _syncPovKey,
                                _syncPartnerKey.isEmpty
                                    ? null
                                    : _syncPartnerKey,
                              );
                            } finally {
                              if (mounted) setState(() => _syncingPov = false);
                            }
                          },
                    icon: const Icon(Icons.sync_rounded, size: 18),
                    label: Text(
                      _syncingPov
                          ? s.tr('Syncing...', 'Menyesuaikan...')
                          : s.tr(
                              'Sync all chats in this episode',
                              'Sesuaikan semua chat di episode ini',
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (widget.onPickDefaultWaWallpaper != null) ...[
          const SizedBox(height: 14),
          Container(
            key: const Key('classic_default_wa_wallpaper_card'),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF1A1E2A),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.wallpaper_rounded,
                      color: Color(0xFFF59E0B),
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        s.tr(
                          'Default WhatsApp Wallpaper',
                          'Wallpaper Bawaan WhatsApp',
                        ),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  s.tr(
                    'WhatsApp slides using the default wallpaper inherit this image automatically.',
                    'Slide WhatsApp yang memakai wallpaper bawaan otomatis menggunakan foto ini.',
                  ),
                  style: const TextStyle(
                    color: Colors.white60,
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
                if (widget.defaultWaWallpaperUrl.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.network(
                      ClassicFase6Logic.resolveDisplayMediaUrl(
                        widget.defaultWaWallpaperUrl,
                      ),
                      height: 92,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        height: 60,
                        color: Colors.white10,
                        alignment: Alignment.center,
                        child: const Icon(
                          Icons.wallpaper_rounded,
                          color: Colors.white38,
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFFCD34D),
                        side: const BorderSide(color: Color(0x66F59E0B)),
                        minimumSize: const Size(0, 48),
                      ),
                      onPressed: _updatingWaWallpaper
                          ? null
                          : () async {
                              setState(() => _updatingWaWallpaper = true);
                              try {
                                await widget.onPickDefaultWaWallpaper!();
                              } finally {
                                if (mounted) {
                                  setState(() => _updatingWaWallpaper = false);
                                }
                              }
                            },
                      icon: const Icon(Icons.photo_library_outlined, size: 16),
                      label: Text(
                        widget.defaultWaWallpaperUrl.isNotEmpty
                            ? s.tr('Change Wallpaper', 'Ganti Wallpaper')
                            : s.tr('Choose Photo', 'Pilih Foto'),
                      ),
                    ),
                    if (widget.defaultWaWallpaperUrl.isNotEmpty &&
                        widget.onClearDefaultWaWallpaper != null)
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: const Color(0xFFE11D48),
                          minimumSize: const Size(0, 48),
                        ),
                        onPressed: _updatingWaWallpaper
                            ? null
                            : () async {
                                setState(() => _updatingWaWallpaper = true);
                                try {
                                  await widget.onClearDefaultWaWallpaper!();
                                } finally {
                                  if (mounted) {
                                    setState(() => _updatingWaWallpaper = false);
                                  }
                                }
                              },
                        icon: const Icon(Icons.delete_outline, size: 16),
                        label: Text(s.tr('Remove', 'Hapus')),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        // Form Card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.03),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      CircleAvatar(
                        radius: 30,
                        backgroundColor: _parseColor(_avatarColor),
                        backgroundImage: _avatarUrl.isNotEmpty
                            ? NetworkImage(
                                ClassicFase6Logic.resolveDisplayMediaUrl(
                                  _avatarUrl,
                                ),
                              )
                            : null,
                        child: _avatarUrl.isEmpty
                            ? Text(
                                (_nameCtrl.text.isEmpty
                                        ? '?'
                                        : _nameCtrl.text[0])
                                    .toUpperCase(),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w700,
                                ),
                              )
                            : null,
                      ),
                      Positioned(
                        right: -4,
                        bottom: -4,
                        child: GestureDetector(
                          onTap: _uploading
                              ? null
                              : () async {
                                  setState(() => _uploading = true);
                                  try {
                                    final url = await widget.onPickAvatar();
                                    if (url != null && mounted) {
                                      setState(() => _avatarUrl = url);
                                    }
                                  } finally {
                                    if (mounted) {
                                      setState(() => _uploading = false);
                                    }
                                  }
                                },
                          child: Container(
                            width: 26,
                            height: 26,
                            decoration: const BoxDecoration(
                              color: Color(0xFFE11D48),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.add_a_photo_rounded,
                              size: 13,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      children: [
                        TextField(
                          controller: _nameCtrl,
                          style: const TextStyle(color: Colors.white, fontSize: 13.5),
                          decoration: InputDecoration(
                            labelText: s.tr('Nickname', 'Panggilan'),
                            isDense: true,
                            border: const OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _handleCtrl,
                          style: const TextStyle(color: Colors.white, fontSize: 13.5),
                          decoration: InputDecoration(
                            labelText: s.tr('Username (without @)', 'Username (tanpa @)'),
                            isDense: true,
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _fullNameCtrl,
                style: const TextStyle(color: Colors.white, fontSize: 13.5),
                decoration: InputDecoration(
                  labelText: s.tr('Full name', 'Nama lengkap'),
                  isDense: true,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Gender',
                style: TextStyle(color: Colors.white60, fontSize: 12),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                children: [
                  for (final g in [
                    ('female', s.tr('Female', 'Cewek')),
                    ('male', s.tr('Male', 'Cowok')),
                    ('unspecified', s.tr('Any', 'Bebas')),
                  ])
                    ChoiceChip(
                      label: Text(g.$2),
                      selected: _gender == g.$1,
                      onSelected: (_) => setState(() => _gender = g.$1),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                s.tr("Character's phone theme", 'Tema HP tokoh ini'),
                style: const TextStyle(color: Colors.white60, fontSize: 12),
              ),
              const SizedBox(height: 6),
              SegmentedButton<String>(
                segments: [
                  ButtonSegment(value: 'auto', label: Text(s.tr('Auto', 'Otomatis'))),
                  ButtonSegment(value: 'light', label: Text(s.tr('Light', 'Terang'))),
                  ButtonSegment(value: 'dark', label: Text(s.tr('Dark', 'Gelap'))),
                ],
                selected: {_defaultTheme},
                onSelectionChanged: (sel) =>
                    setState(() => _defaultTheme = sel.first),
              ),
              const SizedBox(height: 10),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  s.tr(
                    'Main POV Character ("Me" / Right Bubble)',
                    'Tokoh POV Utama ("Aku" / Bubble Kanan)',
                  ),
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                ),
                subtitle: Text(
                  s.tr(
                    'Messages from this character automatically appear on the right side of chats',
                    'Pesan tokoh ini otomatis muncul di sisi kanan chat',
                  ),
                  style: const TextStyle(color: Colors.white54, fontSize: 11.5),
                ),
                value: _isProtagonist,
                onChanged: (v) => setState(() => _isProtagonist = v),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final hex in _avatarColors)
                    GestureDetector(
                      onTap: () => setState(() => _avatarColor = hex),
                      child: Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: _parseColor(hex),
                          shape: BoxShape.circle,
                          border: _avatarColor == hex
                              ? Border.all(color: Colors.white, width: 2.5)
                              : null,
                        ),
                      ),
                    ),
                ],
              ),
              if (others.isNotEmpty) ...[
                const Divider(color: Colors.white12, height: 28),
                Text(
                  s.tr(
                    "Contact name on other characters' phones",
                    'Nama kontaknya di HP tokoh lain',
                  ),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                for (final other in others)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 110,
                          child: Text(
                            s.tr(
                              'on ${other.displayName}',
                              'di HP ${other.displayName}',
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _aliasCtrls.putIfAbsent(
                              other.charKey,
                              () => TextEditingController(),
                            ),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                            ),
                            decoration: InputDecoration(
                              hintText: _nameCtrl.text.isEmpty
                                  ? s.tr('Default nickname', 'Panggilan default')
                                  : _nameCtrl.text,
                              isDense: true,
                              border: const OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  if (_selectedChar != null)
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.redAccent,
                      ),
                      onPressed: () async {
                        final key = _selectedChar!.charKey;
                        await widget.onDeleteCharacter(key);
                      },
                      icon: const Icon(Icons.delete_outline, size: 17),
                      label: Text(s.delete),
                    ),
                  const Spacer(),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFD97706),
                      foregroundColor: Colors.white,
                    ),
                    onPressed: _saving ? null : _submit,
                    icon: const Icon(Icons.save_outlined, size: 17),
                    label: Text(
                      _saving
                          ? s.saving
                          : _selectedChar == null
                          ? s.tr('Add Character', 'Tambah Tokoh')
                          : s.tr('Save Profile', 'Simpan Profil'),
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
