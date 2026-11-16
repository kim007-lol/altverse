import 'package:flutter/material.dart';

import 'classic_studio_logic.dart';

Future<ClassicCastMember?> showClassicCastEditorSheet(
  BuildContext context, {
  ClassicCastMember? existing,
}) {
  return showModalBottomSheet<ClassicCastMember>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF151822),
    builder: (ctx) => _ClassicCastEditorSheet(existing: existing),
  );
}

class _ClassicCastEditorSheet extends StatefulWidget {
  const _ClassicCastEditorSheet({this.existing});
  final ClassicCastMember? existing;

  @override
  State<_ClassicCastEditorSheet> createState() =>
      _ClassicCastEditorSheetState();
}

class _ClassicCastEditorSheetState extends State<_ClassicCastEditorSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _handleCtrl;
  late String _colorHex;
  late String _verified;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.existing?.displayName ?? '');
    _handleCtrl = TextEditingController(text: widget.existing?.handle ?? '');
    _colorHex = widget.existing?.avatarColor ?? '#6366F1';
    _verified = widget.existing?.verifiedTier ?? 'none';
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _handleCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.existing == null
                ? 'Tambah Tokoh Live Cast'
                : 'Edit Tokoh Live Cast',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _nameCtrl,
            style: const TextStyle(color: Colors.white),
            decoration: const InputDecoration(
              labelText: 'Nama Tokoh',
              labelStyle: TextStyle(color: Colors.white70),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _handleCtrl,
            style: const TextStyle(color: Colors.white),
            decoration: const InputDecoration(
              labelText: '@handle',
              labelStyle: TextStyle(color: Colors.white70),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: const [
              '#6366F1',
              '#F59E0B',
              '#EC4899',
              '#10B981',
              '#0EA5E9',
              '#EF4444',
            ].map((hex) {
              final val = int.parse('FF${hex.substring(1)}', radix: 16);
              final selected = _colorHex == hex;
              return ChoiceChip(
                label: Icon(
                  hex == _colorHex ? Icons.check : Icons.circle_outlined,
                  size: 14,
                  color: Colors.white,
                ),
                selected: selected,
                backgroundColor: Color(val),
                selectedColor: Color(val),
                onSelected: (_) => setState(() => _colorHex = hex),
              );
            }).toList(),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: _verified,
            dropdownColor: const Color(0xFF1C202B),
            style: const TextStyle(color: Colors.white),
            decoration: const InputDecoration(
              labelText: 'Centang Verifikasi',
              border: OutlineInputBorder(),
            ),
            items: const [
              DropdownMenuItem(value: 'none', child: Text('Tidak ada')),
              DropdownMenuItem(value: 'blue', child: Text('Biru')),
              DropdownMenuItem(value: 'gold', child: Text('Emas')),
              DropdownMenuItem(value: 'grey', child: Text('Abu')),
            ],
            onChanged: (v) {
              if (v != null) setState(() => _verified = v);
            },
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: () {
              final name = _nameCtrl.text.trim();
              if (name.isEmpty) return;
              final key =
                  widget.existing?.charKey ?? ClassicStudioLogic.makeUid('c');
              final handle = (_handleCtrl.text.trim().isNotEmpty
                      ? _handleCtrl.text.trim()
                      : name.toLowerCase().replaceAll(RegExp(r'\s+'), '_'))
                  .replaceFirst(RegExp(r'^@'), '');
              Navigator.pop(
                context,
                ClassicCastMember(
                  charKey: key,
                  displayName: name,
                  handle: handle,
                  avatarColor: _colorHex,
                  roleColor: _colorHex,
                  verifiedTier: _verified,
                  avatarUrl: widget.existing?.avatarUrl ?? '',
                ),
              );
            },
            child: const Text('Simpan Live Cast'),
          ),
        ],
      ),
    );
  }
}

Future<List<Map<String, dynamic>>?> showClassicOutlinePasteSheet(
  BuildContext context, {
  required List<ClassicCastMember> cast,
  required String activeSkin,
  required String activeTheme,
  required String aspectRatio,
  required String watermarkText,
}) {
  return showModalBottomSheet<List<Map<String, dynamic>>>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF151822),
    builder: (ctx) => _ClassicOutlinePasteSheet(
      cast: cast,
      activeSkin: activeSkin,
      activeTheme: activeTheme,
      aspectRatio: aspectRatio,
      watermarkText: watermarkText,
    ),
  );
}

class _ClassicOutlinePasteSheet extends StatefulWidget {
  const _ClassicOutlinePasteSheet({
    required this.cast,
    required this.activeSkin,
    required this.activeTheme,
    required this.aspectRatio,
    required this.watermarkText,
  });

  final List<ClassicCastMember> cast;
  final String activeSkin;
  final String activeTheme;
  final String aspectRatio;
  final String watermarkText;

  @override
  State<_ClassicOutlinePasteSheet> createState() =>
      _ClassicOutlinePasteSheetState();
}

class _ClassicOutlinePasteSheetState extends State<_ClassicOutlinePasteSheet> {
  final TextEditingController _outlineCtrl = TextEditingController();
  int _perSlide = 6;

  @override
  void dispose() {
    _outlineCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Quick Paste Naskah -> Multi-Slide',
            style: TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Format: Tokoh: pesan (gunakan Kamu: untuk sisi kanan)',
            style: TextStyle(color: Colors.white70, fontSize: 12),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _outlineCtrl,
            maxLines: 6,
            style: const TextStyle(color: Colors.white, fontSize: 13),
            decoration: const InputDecoration(
              hintText: 'Haechan: Lagi di mana?\nKamu: Baru keluar perpus',
              hintStyle: TextStyle(color: Colors.white38),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Text(
                'Bubble / slide:',
                style: TextStyle(color: Colors.white70, fontSize: 12),
              ),
              const SizedBox(width: 8),
              DropdownButton<int>(
                value: _perSlide,
                dropdownColor: const Color(0xFF1C202B),
                style: const TextStyle(color: Colors.white),
                items: const [4, 6, 8, 10]
                    .map((n) => DropdownMenuItem(value: n, child: Text('$n')))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _perSlide = v);
                },
              ),
              const Spacer(),
              FilledButton(
                onPressed: () {
                  final slides = ClassicStudioLogic.parseOutlineDialogueLines(
                    _outlineCtrl.text,
                    widget.cast,
                    messagesPerSlide: _perSlide,
                    defaultSkin: widget.activeSkin,
                    theme: widget.activeTheme,
                    aspectRatio: widget.aspectRatio,
                    watermarkText: widget.watermarkText,
                  );
                  if (slides.isEmpty) return;
                  Navigator.pop(context, slides);
                },
                child: const Text('Generate Slide'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

Future<String?> showClassicEditMessageSheet(
  BuildContext context, {
  required int blockNumber,
  required String initialText,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF151822),
    builder: (ctx) => _ClassicEditMessageSheet(
      blockNumber: blockNumber,
      initialText: initialText,
    ),
  );
}

class _ClassicEditMessageSheet extends StatefulWidget {
  const _ClassicEditMessageSheet({
    required this.blockNumber,
    required this.initialText,
  });

  final int blockNumber;
  final String initialText;

  @override
  State<_ClassicEditMessageSheet> createState() =>
      _ClassicEditMessageSheetState();
}

class _ClassicEditMessageSheetState extends State<_ClassicEditMessageSheet> {
  late final TextEditingController _editCtrl;

  @override
  void initState() {
    super.initState();
    _editCtrl = TextEditingController(text: widget.initialText);
  }

  @override
  void dispose() {
    _editCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Edit Blok #${widget.blockNumber}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _editCtrl,
            maxLines: 3,
            style: const TextStyle(color: Colors.white),
            decoration: const InputDecoration(border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => Navigator.pop(context, _editCtrl.text.trim()),
            child: const Text('Simpan Perubahan Blok'),
          ),
        ],
      ),
    );
  }
}
