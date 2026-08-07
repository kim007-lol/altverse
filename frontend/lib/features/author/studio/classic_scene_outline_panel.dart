import 'package:flutter/material.dart';

import '../../../core/l10n/app_strings.dart';
import 'classic_fase3_ecosystem_logic.dart';
import 'classic_studio_logic.dart';

class ClassicSceneOutlinePanel extends StatefulWidget {
  const ClassicSceneOutlinePanel({
    super.key,
    required this.items,
    required this.cast,
    required this.onChanged,
    required this.onInsertScriptSkeleton,
    this.onDiscussWithAi,
    this.initiallyExpanded = true,
    this.isSaving = false,
  });

  final List<ClassicOutlineItem> items;
  final List<ClassicCastMember> cast;
  final ValueChanged<List<ClassicOutlineItem>> onChanged;
  final ValueChanged<String> onInsertScriptSkeleton;
  final VoidCallback? onDiscussWithAi;
  final bool initiallyExpanded;
  final bool isSaving;

  @override
  State<ClassicSceneOutlinePanel> createState() =>
      _ClassicSceneOutlinePanelState();
}

class _ClassicSceneOutlinePanelState extends State<ClassicSceneOutlinePanel> {
  static const List<(String, String)> _skinOptions = [
    ('', 'Bebas'),
    ('whatsapp', 'WhatsApp'),
    ('imessage_glass', 'iMessage'),
    ('ig_dm', 'DM IG'),
    ('narration', 'Narasi'),
    ('x_post', 'Post X'),
  ];

  late bool _expanded;
  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _summaryCtrl = TextEditingController();
  String _selectedSkin = '';
  String? _editingId;

  @override
  void initState() {
    super.initState();
    _expanded = widget.initiallyExpanded;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _summaryCtrl.dispose();
    super.dispose();
  }

  void _resetForm() {
    setState(() {
      _editingId = null;
      _titleCtrl.clear();
      _summaryCtrl.clear();
      _selectedSkin = '';
    });
  }

  void _startEdit(ClassicOutlineItem item) {
    setState(() {
      _editingId = item.id;
      _titleCtrl.text = item.title;
      _summaryCtrl.text = item.summary;
      _selectedSkin = _skinOptions.any((opt) => opt.$1 == item.targetSkin)
          ? item.targetSkin
          : '';
    });
  }

  void _submitItem() {
    final title = _titleCtrl.text.trim();
    final summary = _summaryCtrl.text.trim();
    if (title.isEmpty && summary.isEmpty) return;

    if (_editingId != null) {
      final updated = [
        for (final item in widget.items)
          if (item.id == _editingId)
            item.copyWith(
              title: title.isEmpty ? item.title : title,
              summary: summary,
              targetSkin: _selectedSkin,
            )
          else
            item,
      ];
      widget.onChanged(updated);
      _resetForm();
      return;
    }

    if (widget.items.length >= kClassicOutlineMaxItems) return;
    final nextItem = ClassicOutlineItem(
      id: ClassicStudioLogic.makeUid('ol'),
      title: title.isEmpty ? 'Adegan ${widget.items.length + 1}' : title,
      summary: summary,
      targetSkin: _selectedSkin,
      done: false,
    );
    widget.onChanged([...widget.items, nextItem]);
    _resetForm();
  }

  void _toggleDone(String id) {
    final updated = [
      for (final item in widget.items)
        if (item.id == id) item.copyWith(done: !item.done) else item,
    ];
    widget.onChanged(updated);
  }

  void _moveItem(int index, int delta) {
    final target = index + delta;
    if (target < 0 || target >= widget.items.length) return;
    final next = [...widget.items];
    final moved = next.removeAt(index);
    next.insert(target, moved);
    widget.onChanged(next);
  }

  void _deleteItem(String id) {
    if (_editingId == id) _resetForm();
    widget.onChanged(widget.items.where((e) => e.id != id).toList());
  }

  String _skinLabel(String key) {
    for (final opt in _skinOptions) {
      if (opt.$1 == key) return opt.$2;
    }
    return key;
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final progress = computeOutlineProgress(widget.items);
    final atLimit =
        _editingId == null && widget.items.length >= kClassicOutlineMaxItems;

    return Container(
      key: const Key('classic_scene_outline_panel'),
      decoration: BoxDecoration(
        color: const Color(0xFF141720),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: const Key('outline_panel_toggle'),
            borderRadius: BorderRadius.circular(18),
            onTap: () => setState(() => _expanded = !_expanded),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.checklist_rounded,
                      color: Color(0xFFF59E0B),
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.tr('Scene Outline', 'Outline Adegan'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            widget.isSaving
                                ? s.tr('Saving outline...', 'Menyimpan outline...')
                                : s.tr(
                                    '${progress.completed}/${progress.total} scenes done',
                                    '${progress.completed}/${progress.total} adegan selesai',
                                  ),
                            key: const Key('outline_progress_label'),
                            style: const TextStyle(
                              color: Color(0xFFFCD34D),
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      _expanded
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      color: Colors.white70,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (progress.total > 0) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: progress.ratio,
                        minHeight: 5,
                        backgroundColor: Colors.white.withValues(alpha: 0.08),
                        color: const Color(0xFFF59E0B),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (widget.items.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1A1E2A),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.08),
                        ),
                      ),
                      child: Text(
                        s.tr(
                          'Plan scenes first, then convert them into a Quick Write script skeleton in one tap.',
                          'Susun poin adegan dulu, lalu ubah menjadi kerangka naskah Tulis Cepat dalam sekali ketuk.',
                        ),
                        style: const TextStyle(
                          color: Colors.white60,
                          fontSize: 12,
                          height: 1.35,
                        ),
                      ),
                    )
                  else
                    Column(
                      children: [
                        for (var i = 0; i < widget.items.length; i++)
                          _buildOutlineRow(widget.items[i], i, s),
                      ],
                    ),
                  const SizedBox(height: 10),
                  // Add / Edit form
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1A1E2A),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.09),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          key: const Key('outline_title_input'),
                          controller: _titleCtrl,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                          ),
                          decoration: InputDecoration(
                            labelText: _editingId != null
                                ? s.tr('Edit scene title', 'Ubah judul adegan')
                                : s.tr('Scene title', 'Judul adegan'),
                            hintText: s.tr(
                              'e.g. Rain at campus gate',
                              'mis. Hujan di gerbang kampus',
                            ),
                            labelStyle: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                            hintStyle: const TextStyle(
                              color: Colors.white38,
                              fontSize: 12,
                            ),
                            isDense: true,
                            border: const OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          key: const Key('outline_summary_input'),
                          controller: _summaryCtrl,
                          maxLines: 2,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12.5,
                          ),
                          decoration: InputDecoration(
                            labelText: s.tr(
                              'Scene beat / summary (optional)',
                              'Ringkasan poin cerita (opsional)',
                            ),
                            labelStyle: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                            isDense: true,
                            border: const OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final opt in _skinOptions)
                              ChoiceChip(
                                label: Text(
                                  opt.$2,
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                                selected: _selectedSkin == opt.$1,
                                onSelected: (_) =>
                                    setState(() => _selectedSkin = opt.$1),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            FilledButton.icon(
                              key: const Key('outline_add_btn'),
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFFD97706),
                                foregroundColor: Colors.white,
                                minimumSize: const Size(48, 48),
                              ),
                              onPressed: atLimit ? null : _submitItem,
                              icon: Icon(
                                _editingId != null
                                    ? Icons.check_rounded
                                    : Icons.add_rounded,
                                size: 17,
                              ),
                              label: Text(
                                _editingId != null
                                    ? s.tr('Update Scene', 'Simpan Adegan')
                                    : atLimit
                                    ? s.tr(
                                        'Max 30 scenes reached',
                                        'Maksimal 30 adegan',
                                      )
                                    : s.tr('Add Scene', 'Tambah Adegan'),
                              ),
                            ),
                            if (_editingId != null)
                              OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(48, 48),
                                ),
                                onPressed: _resetForm,
                                child: Text(s.cancel),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        key: const Key('outline_to_script_btn'),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFD97706),
                          foregroundColor: Colors.white,
                          minimumSize: const Size(48, 48),
                        ),
                        onPressed: widget.items.isEmpty
                            ? null
                            : () {
                                final script = buildScriptSkeletonFromOutline(
                                  widget.items,
                                  widget.cast,
                                );
                                if (script.isNotEmpty) {
                                  widget.onInsertScriptSkeleton(script);
                                }
                              },
                        icon: const Icon(Icons.description_rounded, size: 17),
                        label: Text(
                          s.tr(
                            'Turn Into Script Skeleton',
                            'Jadikan Kerangka Naskah',
                          ),
                        ),
                      ),
                      if (widget.onDiscussWithAi != null)
                        OutlinedButton.icon(
                          key: const Key('outline_discuss_ai_btn'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFFFCD34D),
                            side: const BorderSide(color: Color(0x66F59E0B)),
                            minimumSize: const Size(48, 48),
                          ),
                          onPressed: widget.onDiscussWithAi,
                          icon: const Icon(Icons.psychology_outlined, size: 18),
                          label: Text(
                            s.tr(
                              'Discuss with AI Partner',
                              'Diskusikan di Teman AI',
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildOutlineRow(ClassicOutlineItem item, int index, AppStrings s) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1E2A),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: item.done
              ? const Color(0x66F59E0B)
              : Colors.white.withValues(alpha: 0.08),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 48,
                height: 48,
                child: Checkbox(
                  key: Key('outline_done_${item.id}'),
                  activeColor: const Color(0xFFD97706),
                  value: item.done,
                  onChanged: (_) => _toggleDone(item.id),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${index + 1}. ${item.title}',
                        style: TextStyle(
                          color: item.done ? Colors.white54 : Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          decoration: item.done
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                      if (item.summary.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          item.summary,
                          style: const TextStyle(
                            color: Colors.white60,
                            fontSize: 11.5,
                            height: 1.3,
                          ),
                        ),
                      ],
                      if (item.targetSkin.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0x26F59E0B),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            _skinLabel(item.targetSkin),
                            style: const TextStyle(
                              color: Color(0xFFFCD34D),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 2,
            children: [
              IconButton(
                tooltip: s.tr('Move up', 'Pindah ke atas'),
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: index == 0 ? null : () => _moveItem(index, -1),
                icon: const Icon(
                  Icons.arrow_upward_rounded,
                  size: 17,
                  color: Colors.white70,
                ),
              ),
              IconButton(
                tooltip: s.tr('Move down', 'Pindah ke bawah'),
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: index == widget.items.length - 1
                    ? null
                    : () => _moveItem(index, 1),
                icon: const Icon(
                  Icons.arrow_downward_rounded,
                  size: 17,
                  color: Colors.white70,
                ),
              ),
              IconButton(
                tooltip: s.tr('Edit scene', 'Ubah adegan'),
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: () => _startEdit(item),
                icon: const Icon(
                  Icons.edit_outlined,
                  size: 17,
                  color: Color(0xFFFCD34D),
                ),
              ),
              IconButton(
                tooltip: s.delete,
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: () => _deleteItem(item.id),
                icon: const Icon(
                  Icons.delete_outline,
                  size: 17,
                  color: Color(0xFFF87171),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
