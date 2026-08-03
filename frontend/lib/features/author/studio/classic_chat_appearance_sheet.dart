import 'package:flutter/material.dart';

import '../../../core/l10n/app_strings.dart';
import 'classic_autosplit.dart';
import 'classic_emoji_text.dart';
import 'classic_studio_logic.dart';

Color _parseSwatchHex(String hex) {
  final cleaned = hex.replaceFirst('#', '');
  return Color(int.parse('FF$cleaned', radix: 16));
}

Future<void> showClassicChatAppearanceSheet(
  BuildContext context, {
  required Map<String, dynamic> panel,
  required String aspectRatio,
  required bool isAuthorPro,
  required String watermarkText,
  required bool autoSplitEnabled,
  required String carryOverMode,
  String defaultWaWallpaperUrl = '',
  String emojiStyle = 'native',
  required ValueChanged<String> onChangeSkin,
  required ValueChanged<String> onChangeTheme,
  required ValueChanged<String> onChangeAspectRatio,
  required ValueChanged<Map<String, dynamic>> onPatchDoc,
  required ValueChanged<String> onChangeWatermarkText,
  required ValueChanged<bool> onToggleAutoSplit,
  required ValueChanged<String> onChangeCarryOver,
  ValueChanged<String>? onChangeEmojiStyle,
  required VoidCallback onPickWallpaperPhoto,
  VoidCallback? onPickDefaultWaWallpaper,
  VoidCallback? onClearDefaultWaWallpaper,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF141720),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => _ClassicAppearanceSheetBody(
      initialPanel: panel,
      initialAspectRatio: aspectRatio,
      isAuthorPro: isAuthorPro,
      initialWatermarkText: watermarkText,
      initialAutoSplitEnabled: autoSplitEnabled,
      initialCarryOverMode: carryOverMode,
      defaultWaWallpaperUrl: defaultWaWallpaperUrl,
      initialEmojiStyle: emojiStyle,
      onChangeSkin: onChangeSkin,
      onChangeTheme: onChangeTheme,
      onChangeAspectRatio: onChangeAspectRatio,
      onPatchDoc: onPatchDoc,
      onChangeWatermarkText: onChangeWatermarkText,
      onToggleAutoSplit: onToggleAutoSplit,
      onChangeCarryOver: onChangeCarryOver,
      onChangeEmojiStyle: onChangeEmojiStyle,
      onPickWallpaperPhoto: () {
        Navigator.pop(ctx);
        onPickWallpaperPhoto();
      },
      onPickDefaultWaWallpaper: onPickDefaultWaWallpaper == null
          ? null
          : () {
              Navigator.pop(ctx);
              onPickDefaultWaWallpaper();
            },
      onClearDefaultWaWallpaper: onClearDefaultWaWallpaper == null
          ? null
          : () {
              Navigator.pop(ctx);
              onClearDefaultWaWallpaper();
            },
    ),
  );
}

class _ClassicAppearanceSheetBody extends StatefulWidget {
  const _ClassicAppearanceSheetBody({
    required this.initialPanel,
    required this.initialAspectRatio,
    required this.isAuthorPro,
    required this.initialWatermarkText,
    required this.initialAutoSplitEnabled,
    required this.initialCarryOverMode,
    this.defaultWaWallpaperUrl = '',
    this.initialEmojiStyle = 'native',
    required this.onChangeSkin,
    required this.onChangeTheme,
    required this.onChangeAspectRatio,
    required this.onPatchDoc,
    required this.onChangeWatermarkText,
    required this.onToggleAutoSplit,
    required this.onChangeCarryOver,
    this.onChangeEmojiStyle,
    required this.onPickWallpaperPhoto,
    this.onPickDefaultWaWallpaper,
    this.onClearDefaultWaWallpaper,
  });

  final Map<String, dynamic> initialPanel;
  final String initialAspectRatio;
  final bool isAuthorPro;
  final String initialWatermarkText;
  final bool initialAutoSplitEnabled;
  final String initialCarryOverMode;
  final String defaultWaWallpaperUrl;
  final String initialEmojiStyle;
  final ValueChanged<String> onChangeSkin;
  final ValueChanged<String> onChangeTheme;
  final ValueChanged<String> onChangeAspectRatio;
  final ValueChanged<Map<String, dynamic>> onPatchDoc;
  final ValueChanged<String> onChangeWatermarkText;
  final ValueChanged<bool> onToggleAutoSplit;
  final ValueChanged<String> onChangeCarryOver;
  final ValueChanged<String>? onChangeEmojiStyle;
  final VoidCallback onPickWallpaperPhoto;
  final VoidCallback? onPickDefaultWaWallpaper;
  final VoidCallback? onClearDefaultWaWallpaper;

  @override
  State<_ClassicAppearanceSheetBody> createState() =>
      _ClassicAppearanceSheetBodyState();
}

class _ClassicAppearanceSheetBodyState
    extends State<_ClassicAppearanceSheetBody> {
  late String _skin;
  late String _theme;
  late String _aspectRatio;
  late String _headerStyle;
  late String _wallpaperPreset;
  late String _meBubbleColor;
  late bool _hideWatermark;
  late bool _autoSplit;
  late String _carryOver;
  late String _emojiStyle;
  late final TextEditingController _wmCtrl;

  bool get _isChat =>
      (widget.initialPanel['mode'] ?? 'chat').toString() == 'chat';

  @override
  void initState() {
    super.initState();
    final doc = (widget.initialPanel['doc_json'] as Map?)
            ?.cast<String, dynamic>() ??
        const {};
    _skin = (widget.initialPanel['skin'] ?? 'whatsapp').toString();
    _theme = (widget.initialPanel['theme'] ?? 'light').toString();
    _aspectRatio = widget.initialAspectRatio;
    _headerStyle = (doc['headerStyle'] ??
            (_skin == 'imessage_glass' || _skin == 'whatsapp'
                ? 'glass'
                : 'classic'))
        .toString();
    _wallpaperPreset = (doc['wallpaperPreset'] ??
            ((doc['wallpaperUrl'] ?? '').toString().isNotEmpty
                ? 'custom'
                : _skin == 'whatsapp'
                ? 'default_wa'
                : 'solid'))
        .toString();
    _meBubbleColor = ClassicAutoSplit.sanitizeHexColor(
          doc['meBubbleColor']?.toString(),
        ) ??
        '';
    _hideWatermark = doc['showWatermark'] == false;
    _autoSplit = widget.initialAutoSplitEnabled;
    _carryOver = widget.initialCarryOverMode;
    _emojiStyle = normalizeClassicEmojiStyle(
      doc['emojiStyle'] ?? widget.initialEmojiStyle,
    );
    _wmCtrl = TextEditingController(text: widget.initialWatermarkText);
  }

  @override
  void dispose() {
    _wmCtrl.dispose();
    super.dispose();
  }

  Widget _sectionLabel(String label) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      label,
      style: const TextStyle(
        color: Colors.white60,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
    ),
  );

  static const Map<String, String> _wallpaperLabelEn = {
    'default_wa': 'Default WA',
    'solid': 'Solid',
    'gradient': 'Gradient',
    'sunset': 'Sunset',
    'custom': 'Custom Photo',
  };

  static const Map<String, String> _swatchLabelEn = {
    'hijau': 'Green',
    'abu': 'Gray',
    'putih': 'White',
    'biru': 'Blue',
    'langit': 'Sky',
    'navy': 'Navy',
    'ungu': 'Purple',
    'lavender': 'Lavender',
    'pink': 'Pink',
    'magenta': 'Magenta',
    'merah': 'Red',
    'oranye': 'Orange',
    'senja': 'Sunset',
    'kuning': 'Yellow',
    'mint': 'Mint',
    'tosca': 'Teal',
    'coklat': 'Brown',
    'hitam': 'Black',
  };

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final isId = s.code == 'id';
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.82,
      maxChildSize: 0.94,
      minChildSize: 0.5,
      builder: (_, scrollCtrl) => SafeArea(
        top: false,
        child: ListView(
          controller: scrollCtrl,
          padding: EdgeInsets.fromLTRB(
            18,
            12,
            18,
            MediaQuery.viewInsetsOf(context).bottom + 24,
          ),
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            Text(
              _isChat
                  ? s.tr('Chat appearance', 'Tampilan chat')
                  : s.tr('Slide appearance', 'Tampilan slide'),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 16),
            if (_isChat) ...[
              _sectionLabel(s.tr('App', 'Aplikasi')),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final app in const [
                    ('whatsapp', 'WhatsApp'),
                    ('imessage_glass', 'iMessage'),
                    ('ig_dm', 'IG DM'),
                    ('x_dm', 'X DM'),
                    ('bumble_chat', 'Bumble'),
                    ('line', 'LINE'),
                    ('telegram', 'Telegram'),
                    ('messenger', 'Messenger'),
                    ('discord', 'Discord'),
                  ])
                    ChoiceChip(
                      label: Text(app.$2),
                      selected: _skin == app.$1 ||
                          (app.$1 == 'imessage_glass' && _skin == 'imessage'),
                      onSelected: (_) {
                        setState(() => _skin = app.$1);
                        widget.onChangeSkin(app.$1);
                      },
                    ),
                ],
              ),
              const SizedBox(height: 16),
            ],
            _sectionLabel(s.tr('Mode', 'Mode')),
            SegmentedButton<String>(
              segments: [
                ButtonSegment(
                  value: 'light',
                  label: Text(s.tr('Light', 'Terang')),
                ),
                ButtonSegment(
                  value: 'dark',
                  label: Text(s.tr('Dark', 'Gelap')),
                ),
              ],
              selected: {_theme == 'dark' ? 'dark' : 'light'},
              onSelectionChanged: (sel) {
                final val = sel.first;
                setState(() => _theme = val);
                widget.onChangeTheme(val);
              },
            ),
            const SizedBox(height: 16),
            _sectionLabel(s.tr('Emoji Style', 'Gaya Emoji')),
            SizedBox(
              height: 48,
              child: SegmentedButton<String>(
                key: const Key('classic_emoji_style_toggle'),
                segments: [
                  ButtonSegment(
                    value: 'native',
                    label: Text(s.tr('Device Native', 'Bawaan Perangkat')),
                  ),
                  ButtonSegment(
                    value: 'ios',
                    label: Text(s.tr('iOS Style', 'Gaya iOS')),
                  ),
                ],
                selected: {_emojiStyle == 'ios' ? 'ios' : 'native'},
                onSelectionChanged: (sel) {
                  final val = sel.first;
                  setState(() => _emojiStyle = val);
                  widget.onPatchDoc({'emojiStyle': val});
                  widget.onChangeEmojiStyle?.call(val);
                },
              ),
            ),
            if (_isChat) ...[
              const SizedBox(height: 16),
              _sectionLabel(s.tr('Header style', 'Gaya header')),
              SegmentedButton<String>(
                segments: [
                  ButtonSegment(
                    value: 'glass',
                    label: Text(s.tr('iOS 26 (glass)', 'iOS 26 (kaca)')),
                  ),
                  ButtonSegment(
                    value: 'classic',
                    label: Text(s.tr('Classic', 'Klasik')),
                  ),
                ],
                selected: {_headerStyle == 'classic' ? 'classic' : 'glass'},
                onSelectionChanged: (sel) {
                  final val = sel.first;
                  setState(() => _headerStyle = val);
                  widget.onPatchDoc({'headerStyle': val});
                },
              ),
              const SizedBox(height: 16),
              _sectionLabel('Wallpaper'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final wp in ClassicAutoSplit.wallpaperOptions)
                    ChoiceChip(
                      label: Text(
                        isId
                            ? wp['label']!
                            : (_wallpaperLabelEn[wp['id']] ?? wp['label']!),
                      ),
                      selected: _wallpaperPreset == wp['id'],
                      onSelected: (_) {
                        if (wp['id'] == 'custom') {
                          widget.onPickWallpaperPhoto();
                          return;
                        }
                        setState(() => _wallpaperPreset = wp['id']!);
                        widget.onPatchDoc({
                          'wallpaperPreset': wp['id'],
                          'wallpaperUrl': '',
                        });
                      },
                    ),
                ],
              ),
              if (_skin == 'whatsapp' &&
                  widget.onPickDefaultWaWallpaper != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.04),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.1),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.tr(
                          'Default WhatsApp Wallpaper (all WA slides)',
                          'Wallpaper Bawaan WhatsApp (semua slide WA)',
                        ),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFFFCD34D),
                              side: const BorderSide(color: Color(0x66F59E0B)),
                              minimumSize: const Size(0, 48),
                            ),
                            onPressed: widget.onPickDefaultWaWallpaper,
                            icon: const Icon(Icons.wallpaper_rounded, size: 16),
                            label: Text(
                              widget.defaultWaWallpaperUrl.isNotEmpty
                                  ? s.tr('Change Default WA', 'Ganti Bawaan WA')
                                  : s.tr('Set Default WA', 'Atur Bawaan WA'),
                            ),
                          ),
                          if (widget.defaultWaWallpaperUrl.isNotEmpty &&
                              widget.onClearDefaultWaWallpaper != null)
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                foregroundColor: const Color(0xFFE11D48),
                                minimumSize: const Size(0, 48),
                              ),
                              onPressed: widget.onClearDefaultWaWallpaper,
                              icon: const Icon(Icons.delete_outline, size: 16),
                              label: Text(s.tr('Clear', 'Hapus')),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _sectionLabel(s.tr('My bubble color', 'Warna bubble aku')),
                  if (_meBubbleColor.isNotEmpty)
                    TextButton(
                      onPressed: () {
                        setState(() => _meBubbleColor = '');
                        widget.onPatchDoc({'meBubbleColor': ''});
                      },
                      child: const Text('Reset'),
                    ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final preset in ClassicAutoSplit.bubbleColorPresets)
                    ChoiceChip(
                      avatar: Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: _parseSwatchHex(preset.swatchBg),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.black26),
                        ),
                      ),
                      label: Text(
                        isId
                            ? preset.label
                            : (_swatchLabelEn[preset.id] ?? preset.label),
                      ),
                      selected: _meBubbleColor.toUpperCase() ==
                          preset.hex.toUpperCase(),
                      onSelected: (_) {
                        setState(() => _meBubbleColor = preset.hex);
                        widget.onPatchDoc({'meBubbleColor': preset.hex});
                      },
                    ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            _sectionLabel(s.tr('Episode Aspect Ratio', 'Rasio Episode')),
            Wrap(
              spacing: 8,
              children: [
                for (final r in const ['4:5', '9:16', '3:4', '1:1'])
                  ChoiceChip(
                    label: Text(r),
                    selected: _aspectRatio == r,
                    onSelected: (_) {
                      setState(() => _aspectRatio = r);
                      widget.onChangeAspectRatio(r);
                    },
                  ),
              ],
            ),
            const SizedBox(height: 14),
            _sectionLabel(s.tr('Status Bar Presets', 'Preset Status Bar')),
            Wrap(
              spacing: 8,
              children: [
                for (final entry in [
                  ('pagi_0941', '09:41'),
                  ('malam_2115', '21:15'),
                  ('tengah_malam_2359', '23:59'),
                  ('lowbat_07', s.tr('Low 7%', 'Lowbat 7%')),
                ])
                  ActionChip(
                    label: Text(entry.$2),
                    onPressed: () {
                      final sb = ClassicStudioLogic.statusBarPresets[entry.$1];
                      if (sb != null) {
                        widget.onPatchDoc({
                          'statusBar': Map<String, dynamic>.from(sb),
                        });
                      }
                    },
                  ),
              ],
            ),
            const Divider(color: Colors.white12, height: 28),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: Text(
                s.tr(
                  'Auto-Split chat & narration',
                  'Auto-Split chat & narasi',
                ),
                style: const TextStyle(color: Colors.white, fontSize: 13.5),
              ),
              subtitle: Text(
                s.tr(
                  'Automatically continue on a new slide when messages or narration exceed the screen',
                  'Otomatis lanjut ke slide baru saat pesan/narasi melebihi layar',
                ),
                style: const TextStyle(color: Colors.white54, fontSize: 11.5),
              ),
              value: _autoSplit,
              onChanged: (v) {
                setState(() => _autoSplit = v);
                widget.onToggleAutoSplit(v);
              },
            ),
            if (_autoSplit) ...[
              _sectionLabel(
                s.tr(
                  'Context at top of continued chat slides',
                  'Konteks di atas slide lanjutan chat',
                ),
              ),
              Wrap(
                spacing: 8,
                children: [
                  for (final opt in [
                    ('repeat_last', s.tr('Repeat 1-2 bubbles', 'Ulang 1-2 bubble')),
                    ('divider', s.tr('Subtle divider', 'Pemisah tipis')),
                    ('none', s.tr('No repeat', 'Tanpa ulang')),
                  ])
                    ChoiceChip(
                      label: Text(opt.$2),
                      selected: _carryOver == opt.$1,
                      onSelected: (_) {
                        setState(() => _carryOver = opt.$1);
                        widget.onChangeCarryOver(opt.$1);
                      },
                    ),
                ],
              ),
            ],
            const Divider(color: Colors.white12, height: 28),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  s.tr('Slide Watermark', 'Watermark Slide'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (!widget.isAuthorPro)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0x33F59E0B),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      s.tr('Author Pro: No WM', 'Author Pro: Tanpa WM'),
                      style: const TextStyle(
                        color: Color(0xFFFCD34D),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
            if (widget.isAuthorPro)
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  s.tr(
                    'Hide watermark (Author Pro)',
                    'Sembunyikan watermark (Author Pro)',
                  ),
                  style: const TextStyle(color: Color(0xFFFCD34D), fontSize: 13),
                ),
                value: _hideWatermark,
                onChanged: (v) {
                  setState(() => _hideWatermark = v);
                  widget.onPatchDoc({'showWatermark': !v});
                },
              ),
            if (!_hideWatermark)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: TextField(
                  controller: _wmCtrl,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: InputDecoration(
                    labelText: s.tr('Watermark text', 'Teks watermark'),
                    labelStyle: const TextStyle(color: Colors.white54),
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.05),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onChanged: widget.onChangeWatermarkText,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
