import 'package:flutter/material.dart';

import 'package:au_reader/core/l10n/app_strings.dart';
import 'package:au_reader/core/services/image_service.dart';
import 'classic_dating_logic.dart';
import 'classic_fase6_logic.dart';
import 'classic_studio_logic.dart';

class ClassicDatingEditorPanel extends StatefulWidget {
  const ClassicDatingEditorPanel({
    super.key,
    required this.panelUid,
    required this.panel,
    required this.cast,
    required this.onPatchDoc,
    required this.onChangeSkin,
  });

  final String panelUid;
  final Map<String, dynamic> panel;
  final List<ClassicCastMember> cast;
  final ValueChanged<Map<String, dynamic>> onPatchDoc;
  final ValueChanged<String> onChangeSkin;

  @override
  State<ClassicDatingEditorPanel> createState() =>
      _ClassicDatingEditorPanelState();
}

class _ClassicDatingEditorPanelState extends State<ClassicDatingEditorPanel> {
  bool _uploading = false;

  String get _skin =>
      ClassicDatingLogic.normalizeSkin(widget.panel['skin']?.toString());

  Map<String, dynamic> get _doc =>
      (widget.panel['doc_json'] as Map?)?.cast<String, dynamic>() ?? const {};

  Future<void> _pickAndUploadField(String fieldKey) async {
    setState(() => _uploading = true);
    try {
      final url = await ImageService.pickAndUploadToR2();
      if (url != null && url.isNotEmpty && mounted) {
        widget.onPatchDoc({fieldKey: ClassicFase6Logic.sanitizeMediaUrl(url)});
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  InputDecoration _dec(String label) => InputDecoration(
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

  Widget _field(
    String id,
    String label,
    String value,
    ValueChanged<String> onChanged, {
    int maxLines = 1,
    TextInputType? keyboardType,
  }) {
    return TextFormField(
      key: ValueKey('${widget.panelUid}_${_skin}_$id'),
      initialValue: value,
      maxLines: maxLines,
      keyboardType: keyboardType,
      style: const TextStyle(color: Colors.white, fontSize: 13),
      decoration: _dec(label),
      onChanged: onChanged,
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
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
              key: const Key('classic_dating_skin_toggle'),
              style: ButtonStyle(
                backgroundColor: WidgetStateProperty.resolveWith((states) {
                  if (states.contains(WidgetState.selected)) {
                    return const Color(0x33F59E0B);
                  }
                  return const Color(0xFF1A1E2A);
                }),
                foregroundColor: WidgetStateProperty.resolveWith((states) {
                  if (states.contains(WidgetState.selected)) {
                    return const Color(0xFFFCD34D);
                  }
                  return Colors.white70;
                }),
                side: WidgetStateProperty.resolveWith((states) {
                  return BorderSide(
                    color: states.contains(WidgetState.selected)
                        ? const Color(0xFFF59E0B)
                        : Colors.white12,
                  );
                }),
              ),
              segments: [
                ButtonSegment(
                  value: 'bumble_swipe',
                  label: Text(s.tr('Swipe Card', 'Kartu Swipe')),
                ),
                ButtonSegment(
                  value: 'bumble_match',
                  label: Text(s.tr("It's a Match", 'Match')),
                ),
              ],
              selected: {_skin},
              onSelectionChanged: (sel) {
                if (sel.isNotEmpty) widget.onChangeSkin(sel.first);
              },
            ),
          ),
          const SizedBox(height: 12),
          if (_skin == 'bumble_match') ..._matchFields(s) else ..._swipeFields(s),
        ],
      ),
    );
  }

  List<Widget> _swipeFields(AppStrings s) {
    final d = ClassicDatingLogic.extractBumbleSwipeDoc(_doc);
    final photoCount = (d['photoCount'] as int?) ?? 4;
    final activeIdx = (d['activePhotoIndex'] as int?) ?? 1;
    final swipeState = d['swipeState'].toString();
    final charKey = d['characterKey'].toString();

    return [
      if (widget.cast.isNotEmpty) ...[
        Text(
          s.tr('Pick from Cast (1-tap)', 'Pilih dari Cast (1-tap)'),
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final c in widget.cast)
              ChoiceChip(
                label: Text(c.displayName),
                selected: charKey == c.charKey,
                onSelected: (_) {
                  final safeAvatar = ClassicFase6Logic.sanitizeMediaUrl(
                    c.avatarUrl,
                  );
                  widget.onPatchDoc({
                    'characterKey': c.charKey,
                    'name': c.displayName,
                    if (safeAvatar.isNotEmpty) 'cardPhotoUrl': safeAvatar,
                    'verified': c.verifiedTier != 'none',
                  });
                },
              ),
          ],
        ),
        const SizedBox(height: 10),
      ],
      Row(
        children: [
          Expanded(
            flex: 3,
            child: _field(
              'name_$charKey',
              s.tr('Name', 'Nama'),
              d['name'].toString(),
              (v) => widget.onPatchDoc({'name': v}),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _field(
              'age',
              s.tr('Age', 'Umur'),
              d['age'].toString(),
              (v) {
                final parsed = int.tryParse(v.trim());
                if (parsed != null) {
                  widget.onPatchDoc({'age': parsed.clamp(18, 99)});
                }
              },
              keyboardType: TextInputType.number,
            ),
          ),
        ],
      ),
      const SizedBox(height: 6),
      SwitchListTile.adaptive(
        contentPadding: EdgeInsets.zero,
        title: Text(
          s.tr('Verified badge', 'Lencana terverifikasi'),
          style: const TextStyle(color: Colors.white, fontSize: 13),
        ),
        value: d['verified'] == true,
        onChanged: (v) => widget.onPatchDoc({'verified': v}),
      ),
      const SizedBox(height: 6),
      _field(
        'job',
        s.tr('Job / Role', 'Pekerjaan'),
        d['job'].toString(),
        (v) => widget.onPatchDoc({'job': v}),
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(
            child: _field(
              'school',
              s.tr('School / Campus', 'Kampus / Sekolah'),
              d['school'].toString(),
              (v) => widget.onPatchDoc({'school': v}),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _field(
              'distance',
              s.tr('Distance', 'Jarak'),
              d['distance'].toString(),
              (v) => widget.onPatchDoc({'distance': v}),
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      _field(
        'bio',
        s.tr('Bio', 'Bio'),
        d['bio'].toString(),
        (v) => widget.onPatchDoc({'bio': v}),
        maxLines: 3,
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(
            child: _field(
              'cardPhotoUrl_${d['cardPhotoUrl']}',
              s.tr('Card Photo URL', 'URL Foto Kartu'),
              d['cardPhotoUrl'].toString(),
              (v) => widget.onPatchDoc({
                'cardPhotoUrl': ClassicFase6Logic.sanitizeMediaUrl(v),
              }),
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: _uploading ? null : () => _pickAndUploadField('cardPhotoUrl'),
            icon: const Icon(Icons.photo_library_outlined, size: 16),
            label: Text(_uploading ? '...' : s.tr('Pick', 'Pilih')),
          ),
        ],
      ),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFF1A1E2A),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    s.tr(
                      'Photo $activeIdx of $photoCount',
                      'Foto ke-$activeIdx dari $photoCount',
                    ),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  tooltip: s.tr('Previous photo', 'Foto sebelumnya'),
                  onPressed: activeIdx > 1
                      ? () => widget.onPatchDoc({
                          'activePhotoIndex': activeIdx - 1,
                        })
                      : null,
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                IconButton(
                  constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  tooltip: s.tr('Next photo', 'Foto berikutnya'),
                  onPressed: activeIdx < photoCount
                      ? () => widget.onPatchDoc({
                          'activePhotoIndex': activeIdx + 1,
                        })
                      : null,
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ],
            ),
            Row(
              children: [
                Text(
                  s.tr('Total photos:', 'Jumlah foto:'),
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
                const SizedBox(width: 8),
                for (var n = 1; n <= 6; n++)
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: ChoiceChip(
                      label: Text('$n'),
                      selected: photoCount == n,
                      onSelected: (_) {
                        final clampedActive = activeIdx.clamp(1, n);
                        widget.onPatchDoc({
                          'photoCount': n,
                          'activePhotoIndex': clampedActive,
                        });
                      },
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Text(
        s.tr('Swipe state', 'Status swipe'),
        style: const TextStyle(
          color: Colors.white70,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
      const SizedBox(height: 6),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final opt in [
            ('none', s.tr('Not swiped', 'Belum swipe')),
            ('left', s.tr('Swipe left / pass', 'Geser kiri / tidak suka')),
            ('right', s.tr('Swipe right / like', 'Geser kanan / suka')),
          ])
            ChoiceChip(
              key: Key('bumble_swipe_state_${opt.$1}'),
              label: Text(opt.$2),
              selected: swipeState == opt.$1,
              onSelected: (_) => widget.onPatchDoc({'swipeState': opt.$1}),
            ),
        ],
      ),
    ];
  }

  List<Widget> _matchFields(AppStrings s) {
    final d = ClassicDatingLogic.extractBumbleMatchDoc(_doc);
    final char1 = d['characterKey'].toString();
    final char2 = d['secondCharacterKey'].toString();

    return [
      if (widget.cast.isNotEmpty) ...[
        Text(
          s.tr('First Person (Cast)', 'Tokoh Pertama (Cast)'),
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final c in widget.cast)
              ChoiceChip(
                label: Text(c.displayName),
                selected: char1 == c.charKey,
                onSelected: (_) => widget.onPatchDoc({
                  'characterKey': c.charKey,
                  'matchName': c.displayName,
                  'matchAvatarUrl': ClassicFase6Logic.sanitizeMediaUrl(
                    c.avatarUrl,
                  ),
                }),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          s.tr('Second Person (Cast)', 'Tokoh Kedua (Cast)'),
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final c in widget.cast)
              ChoiceChip(
                label: Text(c.displayName),
                selected: char2 == c.charKey,
                onSelected: (_) => widget.onPatchDoc({
                  'secondCharacterKey': c.charKey,
                  'secondName': c.displayName,
                  'secondAvatarUrl': ClassicFase6Logic.sanitizeMediaUrl(
                    c.avatarUrl,
                  ),
                }),
              ),
          ],
        ),
        const SizedBox(height: 10),
      ],
      Row(
        children: [
          Expanded(
            child: _field(
              'matchName_$char1',
              s.tr('First Name', 'Nama 1'),
              d['matchName'].toString(),
              (v) => widget.onPatchDoc({'matchName': v}),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _field(
              'secondName_$char2',
              s.tr('Second Name', 'Nama 2'),
              d['secondName'].toString(),
              (v) => widget.onPatchDoc({'secondName': v}),
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: _uploading
                ? null
                : () => _pickAndUploadField('matchAvatarUrl'),
            icon: const Icon(Icons.person_outline_rounded, size: 16),
            label: Text(s.tr('Avatar 1', 'Foto Tokoh 1')),
          ),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: _uploading
                ? null
                : () => _pickAndUploadField('secondAvatarUrl'),
            icon: const Icon(Icons.person_outline_rounded, size: 16),
            label: Text(s.tr('Avatar 2', 'Foto Tokoh 2')),
          ),
        ],
      ),
      const SizedBox(height: 8),
      _field(
        'headline',
        s.tr('Headline', 'Judul Match'),
        d['headline'].toString(),
        (v) => widget.onPatchDoc({'headline': v}),
      ),
      const SizedBox(height: 8),
      _field(
        'subtitle',
        s.tr('Subtitle', 'Subjudul'),
        d['subtitle'].toString(),
        (v) => widget.onPatchDoc({'subtitle': v}),
        maxLines: 2,
      ),
      const SizedBox(height: 8),
      _field(
        'ctaText',
        s.tr('Prompt Text', 'Teks Tombol / Prompt'),
        d['ctaText'].toString(),
        (v) => widget.onPatchDoc({'ctaText': v}),
      ),
    ];
  }
}
