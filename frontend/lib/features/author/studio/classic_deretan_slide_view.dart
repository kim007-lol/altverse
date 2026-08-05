import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/l10n/app_strings.dart';
import 'classic_autosplit.dart';
import 'classic_slide_canvas.dart';
import 'classic_studio_logic.dart';

class ClassicDeretanSlideView extends StatefulWidget {
  const ClassicDeretanSlideView({
    super.key,
    required this.panels,
    required this.selectedIdx,
    required this.cast,
    required this.aspectRatio,
    required this.watermarkText,
    required this.targetSlides,
    required this.onChangeTargetSlides,
    required this.onSelectSlide,
    required this.onOpenAddPicker,
    required this.onDeleteSlide,
    required this.onDeleteMultipleSlides,
    required this.onMoveOverflow,
    required this.isMovingOverflow,
    required this.onExportSelected,
    required this.onShareToXGroup,
    required this.isExporting,
    this.seriesTitle = '',
    this.episodeTitle = '',
    this.episodeNumber,
    this.seriesSynopsis = '',
    this.shareUrl = '',
    this.defaultWaWallpaperUrl,
    this.emojiStyle = 'native',
    this.exportCurrent = 0,
    this.exportTotal = 0,
    this.onCancelExport,
    this.onExportWithPreset,
  });

  final List<Map<String, dynamic>> panels;
  final int selectedIdx;
  final List<ClassicCastMember> cast;
  final String aspectRatio;
  final String watermarkText;
  final int targetSlides;
  final ValueChanged<int> onChangeTargetSlides;
  final ValueChanged<int> onSelectSlide;
  final VoidCallback onOpenAddPicker;
  final ValueChanged<int> onDeleteSlide;
  final ValueChanged<List<int>> onDeleteMultipleSlides;
  final VoidCallback onMoveOverflow;
  final bool isMovingOverflow;
  final void Function(List<int> indices, String format) onExportSelected;
  final void Function(List<int> groupIndices, int postNum, int totalPosts)
      onShareToXGroup;
  final bool isExporting;
  final String seriesTitle;
  final String episodeTitle;
  final num? episodeNumber;
  final String seriesSynopsis;
  final String shareUrl;
  final String? defaultWaWallpaperUrl;
  final String emojiStyle;
  final int exportCurrent;
  final int exportTotal;
  final VoidCallback? onCancelExport;
  final void Function(List<int> indices, String format, String presetId)?
      onExportWithPreset;

  @override
  State<ClassicDeretanSlideView> createState() =>
      _ClassicDeretanSlideViewState();
}

class _ClassicDeretanSlideViewState extends State<ClassicDeretanSlideView> {
  bool _selectMode = false;
  final List<int> _selectedOrder = [];

  String _shortLabel(Map<String, dynamic> panel, AppStrings s) {
    final mode = (panel['mode'] ?? 'chat').toString();
    final skin = (panel['skin'] ?? '').toString();
    if (mode == 'narration') return s.tr('Narration', 'Narasi');
    if (mode == 'call') return s.tr('Phone Call', 'Telepon');
    if (mode == 'lockscreen') return s.tr('Lock Screen', 'Layar Notif');
    if (mode == 'image') return s.tr('Image', 'Gambar');
    if (mode == 'cover') return 'Cover';
    if (mode == 'post') {
      if (skin == 'twitter') return s.tr('X Post', 'Post X');
      if (skin == 'instagram') return s.tr('IG Post', 'Post IG');
      return 'Post';
    }
    if (mode == 'story') return 'IG Story';
    if (mode == 'profile') return s.tr('Profile', 'Profil');
    if (mode == 'inbox') return s.tr('IG Notifs', 'Notif IG');
    if (mode == 'chat') {
      if (skin == 'whatsapp') return 'WhatsApp';
      if (skin == 'imessage_glass' || skin == 'imessage') return 'iMessage';
      if (skin == 'ig_dm') return 'IG DM';
      if (skin == 'line') return 'LINE';
      if (skin == 'telegram') return 'Telegram';
      if (skin == 'discord') return 'Discord';
      return 'Chat';
    }
    return mode;
  }

  String _previewSnippet(Map<String, dynamic> panel) {
    final doc = panel['doc_json'] is Map
        ? Map<String, dynamic>.from(panel['doc_json'] as Map)
        : const <String, dynamic>{};
    final messages = doc['messages'];
    if (messages is List) {
      for (final m in messages) {
        if (m is Map) {
          final txt = '${m['text'] ?? m['body'] ?? ''}'.trim();
          if (txt.isNotEmpty) {
            final sender = '${m['sender'] ?? ''}'.trim();
            final raw = sender.isNotEmpty ? '$sender: $txt' : txt;
            return raw.replaceAll(RegExp(r'\s+'), ' ');
          }
        }
      }
    }
    final paragraphs = doc['paragraphs'];
    if (paragraphs is String && paragraphs.trim().isNotEmpty) {
      return paragraphs.trim().replaceAll(RegExp(r'\s+'), ' ');
    }
    if (paragraphs is List) {
      for (final p in paragraphs) {
        final s = '$p'.trim();
        if (s.isNotEmpty) return s.replaceAll(RegExp(r'\s+'), ' ');
      }
    }
    for (final key in const [
      'postText',
      'caption',
      'text',
      'body',
      'titleText',
      'title',
      'headerName',
      'contactName',
    ]) {
      final v = '${doc[key] ?? ''}'.trim();
      if (v.isNotEmpty) return v.replaceAll(RegExp(r'\s+'), ' ');
    }
    return '';
  }

  List<int> get _activeIndices {
    if (_selectMode && _selectedOrder.isNotEmpty) {
      return List<int>.from(_selectedOrder);
    }
    return List<int>.generate(widget.panels.length, (i) => i);
  }

  Future<void> _copyPromoCopy(BuildContext context) async {
    final s = context.strings;
    final copy = buildEpisodePromoCopy(
      seriesTitle: widget.seriesTitle,
      episodeNumber: widget.episodeNumber,
      episodeTitle: widget.episodeTitle,
      synopsis: widget.seriesSynopsis,
      url: widget.shareUrl,
      isIndonesian: s.code == 'id',
    );
    await Clipboard.setData(ClipboardData(text: copy));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          s.tr(
            'Title, synopsis, and link copied to clipboard.',
            'Judul, sinopsis, dan tautan disalin ke papan klip.',
          ),
        ),
        backgroundColor: const Color(0xFF10B981),
      ),
    );
  }

  void _openPlatformExportSheet() {
    final s = context.strings;
    final isId = s.code == 'id';
    String selectedPresetId = 'instagram';

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF141720),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final preset = classicExportPresetById(selectedPresetId);
          final sampleFilename = buildClassicExportFilename(
            slideIndex: _activeIndices.isEmpty ? 1 : _activeIndices.first + 1,
            episodeNumber: widget.episodeNumber,
            episodeTitle: widget.episodeTitle.isEmpty
                ? 'Episode'
                : widget.episodeTitle,
            seriesTitle: widget.seriesTitle.isEmpty
                ? 'Altverse'
                : widget.seriesTitle,
            ext: 'png',
          );
          final targetIndices = preset.id == 'instagram' &&
                  _activeIndices.length > preset.maxSlidesPerBatch
              ? _activeIndices.take(preset.maxSlidesPerBatch).toList()
              : _activeIndices;

          return SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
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
                    s.tr('Export & Promo Presets', 'Ekspor & Preset Platform'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    s.tr(
                      'Choose a target platform for automatic aspect ratio, batching, and clean filenames.',
                      'Pilih platform tujuan untuk rasio, pengelompokan, dan nama berkas otomatis yang rapi.',
                    ),
                    style: const TextStyle(
                      color: Colors.white60,
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final p in classicExportPresets)
                        ChoiceChip(
                          key: Key('export_preset_${p.id}'),
                          label: Text(p.shortLabel),
                          selected: selectedPresetId == p.id,
                          selectedColor: const Color(0x33F59E0B),
                          side: BorderSide(
                            color: selectedPresetId == p.id
                                ? const Color(0xFFF59E0B)
                                : Colors.white24,
                          ),
                          labelStyle: TextStyle(
                            color: selectedPresetId == p.id
                                ? const Color(0xFFFCD34D)
                                : Colors.white70,
                            fontWeight: FontWeight.w600,
                          ),
                          onSelected: (_) =>
                              setModalState(() => selectedPresetId = p.id),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1A1E2A),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.1),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          preset.label,
                          style: const TextStyle(
                            color: Color(0xFFFCD34D),
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          isId ? preset.subtitleId : preset.subtitleEn,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          s.tr(
                            'File name: $sampleFilename',
                            'Nama berkas: $sampleFilename',
                          ),
                          style: const TextStyle(
                            color: Colors.white54,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        key: const Key('export_sheet_run_btn'),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFD97706),
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 48),
                        ),
                        onPressed: targetIndices.isEmpty
                            ? null
                            : () {
                                Navigator.pop(ctx);
                                if (preset.id == 'x') {
                                  _openShareXSheet();
                                } else {
                                  final fmt = targetIndices.length == 1
                                      ? 'png'
                                      : 'zip';
                                  if (widget.onExportWithPreset != null) {
                                    widget.onExportWithPreset!(
                                      targetIndices,
                                      fmt,
                                      preset.id,
                                    );
                                  } else {
                                    widget.onExportSelected(targetIndices, fmt);
                                  }
                                }
                              },
                        icon: Icon(
                          preset.id == 'x'
                              ? Icons.share_rounded
                              : Icons.download_rounded,
                          size: 17,
                        ),
                        label: Text(
                          preset.id == 'x'
                              ? s.tr('Open X Thread Batches', 'Buka Paket Utas X')
                              : s.tr(
                                  'Export ${targetIndices.length} slides (${preset.shortLabel})',
                                  'Ekspor ${targetIndices.length} slide (${preset.shortLabel})',
                                ),
                        ),
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white24),
                          minimumSize: const Size(0, 48),
                        ),
                        onPressed: _activeIndices.isEmpty
                            ? null
                            : () {
                                Navigator.pop(ctx);
                                if (widget.onExportWithPreset != null) {
                                  widget.onExportWithPreset!(
                                    _activeIndices,
                                    'pdf',
                                    preset.id,
                                  );
                                } else {
                                  widget.onExportSelected(_activeIndices, 'pdf');
                                }
                              },
                        icon: const Icon(Icons.picture_as_pdf_outlined, size: 17),
                        label: const Text('PDF'),
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFFFCD34D),
                          side: const BorderSide(color: Color(0x66F59E0B)),
                          minimumSize: const Size(0, 48),
                        ),
                        onPressed: () {
                          Navigator.pop(ctx);
                          _copyPromoCopy(context);
                        },
                        icon: const Icon(Icons.content_copy_rounded, size: 16),
                        label: Text(
                          s.tr(
                            'Copy Title + Synopsis + Link',
                            'Salin Judul + Sinopsis + Tautan',
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _openShareXSheet() {
    final s = context.strings;
    final groups = ClassicAutoSplit.chunkSlidesForX(_activeIndices, perPost: 4);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF141720),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        maxChildSize: 0.92,
        builder: (_, ctrl) => SafeArea(
          top: false,
          child: ListView(
            controller: ctrl,
            padding: const EdgeInsets.all(18),
            children: [
              Text(
                s.tr(
                  'Share to X (${_activeIndices.length} slides · ${groups.length} posts)',
                  'Bagikan ke X (${_activeIndices.length} slide · ${groups.length} post)',
                ),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                s.tr(
                  'Automatically grouped into 4 images per post so you can paste them in order into an X thread.',
                  'Otomatis dibagi per 4 gambar agar siap ditempel berurutan di thread X.',
                ),
                style: const TextStyle(color: Colors.white60, fontSize: 12),
              ),
              const SizedBox(height: 14),
              for (var g = 0; g < groups.length; g++)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.04),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.1),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.tr(
                                'Post ${g + 1} / ${groups.length}',
                                'Postingan ${g + 1} / ${groups.length}',
                              ),
                              style: const TextStyle(
                                color: Color(0xFFFCD34D),
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              s.tr(
                                'Slides ${groups[g].map((i) => i + 1).join(', ')} (${groups[g].length} images)',
                                'Slide ${groups[g].map((i) => i + 1).join(', ')} (${groups[g].length} gambar)',
                              ),
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF0284C7),
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () {
                          Navigator.pop(ctx);
                          widget.onShareToXGroup(
                            groups[g],
                            g + 1,
                            groups.length,
                          );
                        },
                        icon: const Icon(Icons.share_rounded, size: 16),
                        label: Text(s.share),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final safeTarget = widget.targetSlides.clamp(5, 100);
    final count = widget.panels.length;
    final overflowCount = (count - safeTarget).clamp(0, 1000);
    final progress = (count / safeTarget).clamp(0.0, 1.0);
    final groups = ClassicAutoSplit.chunkSlidesForX(_activeIndices, perPost: 4);

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 96),
      children: [
        // Progress + Header Card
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
                      s.tr('Slide deck', 'Deretan slide'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _selectMode
                          ? const Color(0xFFFCD34D)
                          : Colors.white,
                      side: BorderSide(
                        color: _selectMode
                            ? const Color(0xFFF59E0B)
                            : Colors.white24,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                    ),
                    onPressed: () {
                      setState(() {
                        _selectMode = !_selectMode;
                        if (!_selectMode) _selectedOrder.clear();
                      });
                    },
                    icon: const Icon(Icons.checklist_rounded, size: 16),
                    label: Text(
                      _selectMode
                          ? s.tr(
                              'Done (${_selectedOrder.length})',
                              'Selesai (${_selectedOrder.length})',
                            )
                          : s.tr('Multi-select', 'Pilih banyak'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFD97706),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                    onPressed: widget.onOpenAddPicker,
                    icon: const Icon(Icons.add, size: 16),
                    label: Text(s.tr('Add', 'Tambah')),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Text(
                    s.tr('$count / $safeTarget slides', '$count / $safeTarget slide'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  const Text(
                    'Target:',
                    style: TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: safeTarget > 5
                        ? () => widget.onChangeTargetSlides(safeTarget - 5)
                        : null,
                    icon: const Icon(
                      Icons.remove_circle_outline,
                      size: 18,
                      color: Colors.white70,
                    ),
                  ),
                  Text(
                    '$safeTarget',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: safeTarget < 100
                        ? () => widget.onChangeTargetSlides(safeTarget + 5)
                        : null,
                    icon: const Icon(
                      Icons.add_circle_outline,
                      size: 18,
                      color: Colors.white70,
                    ),
                  ),
                ],
              ),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 7,
                  backgroundColor: Colors.white12,
                  color: overflowCount > 0
                      ? const Color(0xFFF43F5E)
                      : const Color(0xFFF59E0B),
                ),
              ),
              if (overflowCount > 0) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0x26F59E0B),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0x66F59E0B)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.tr(
                          'This episode has $overflowCount slides over the target of $safeTarget slides. You can keep editing or move slides #${safeTarget + 1}..#$count to the next episode.',
                          'Episode ini punya $overflowCount slide kelebihan dari target $safeTarget slide. Kamu tetap boleh lanjut atau pindahkan slide #${safeTarget + 1}..#$count ke episode berikutnya.',
                        ),
                        style: const TextStyle(
                          color: Color(0xFFFEF3C7),
                          fontSize: 12,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 8),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFF59E0B),
                          foregroundColor: const Color(0xFF0F172A),
                        ),
                        onPressed:
                            widget.isMovingOverflow ? null : widget.onMoveOverflow,
                        icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                        label: Text(
                          widget.isMovingOverflow
                              ? s.tr('Moving...', 'Memindahkan...')
                              : s.tr('Move Overflow', 'Pindahkan Kelebihan'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (widget.isExporting) ...[
          Container(
            key: const Key('classic_export_progress_banner'),
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF1A1E2A),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0x66F59E0B)),
            ),
            child: Row(
              children: [
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: Color(0xFFF59E0B),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    widget.exportTotal > 0
                        ? s.tr(
                            'Generating image ${widget.exportCurrent} / ${widget.exportTotal}...',
                            'Membuat gambar ${widget.exportCurrent} / ${widget.exportTotal}...',
                          )
                        : s.tr(
                            'Preparing export...',
                            'Menyiapkan ekspor...',
                          ),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (widget.onCancelExport != null)
                  TextButton(
                    key: const Key('classic_export_cancel_btn'),
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFFE11D48),
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: widget.onCancelExport,
                    child: Text(s.tr('Cancel', 'Batalkan')),
                  ),
              ],
            ),
          ),
        ],
        // Export & Promo Action Bar
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              key: const Key('classic_export_presets_btn'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFD97706),
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 48),
              ),
              onPressed: widget.isExporting || _activeIndices.isEmpty
                  ? null
                  : _openPlatformExportSheet,
              icon: const Icon(Icons.download_rounded, size: 17),
              label: Text(
                s.tr('Export (IG / X / TikTok)', 'Ekspor (IG / X / TikTok)'),
              ),
            ),
            OutlinedButton.icon(
              key: const Key('classic_copy_promo_btn'),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFFFCD34D),
                side: const BorderSide(color: Color(0x66F59E0B)),
                minimumSize: const Size(0, 48),
              ),
              onPressed: () => _copyPromoCopy(context),
              icon: const Icon(Icons.content_copy_rounded, size: 16),
              label: Text(
                s.tr(
                  'Copy Title + Synopsis + Link',
                  'Salin Judul + Sinopsis + Tautan',
                ),
              ),
            ),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF7DD3FC),
                side: const BorderSide(color: Color(0x5538BDF8)),
                minimumSize: const Size(0, 48),
              ),
              onPressed: widget.isExporting || _activeIndices.isEmpty
                  ? null
                  : _openShareXSheet,
              icon: const Icon(Icons.share_rounded, size: 15),
              label: Text(
                s.tr(
                  'Share to X (${groups.length} posts)',
                  'Bagikan ke X (${groups.length} post)',
                ),
              ),
            ),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF6EE7B7),
                side: const BorderSide(color: Color(0x5510B981)),
                minimumSize: const Size(0, 48),
              ),
              onPressed: widget.isExporting || _activeIndices.isEmpty
                  ? null
                  : () => widget.onExportSelected(
                      _activeIndices,
                      _activeIndices.length == 1 ? 'png' : 'zip',
                    ),
              icon: const Icon(Icons.download_rounded, size: 15),
              label: Text(
                _activeIndices.length == 1
                    ? s.tr('Save PNG', 'Simpan PNG')
                    : s.tr('Save ZIP', 'Simpan ZIP'),
              ),
            ),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Colors.white24),
                minimumSize: const Size(0, 48),
              ),
              onPressed: widget.isExporting || _activeIndices.isEmpty
                  ? null
                  : () => widget.onExportSelected(_activeIndices, 'pdf'),
              icon: const Icon(Icons.picture_as_pdf_outlined, size: 15),
              label: const Text('PDF'),
            ),
            if (_selectMode && _selectedOrder.isNotEmpty)
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFFDA4AF),
                  side: const BorderSide(color: Color(0x66F43F5E)),
                ),
                onPressed: () {
                  final toDelete = List<int>.from(_selectedOrder);
                  setState(() => _selectedOrder.clear());
                  widget.onDeleteMultipleSlides(toDelete);
                },
                icon: const Icon(Icons.delete_outline, size: 15),
                label: Text(
                  s.tr(
                    'Delete (${_selectedOrder.length})',
                    'Hapus (${_selectedOrder.length})',
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        // 3-Column Visual Grid
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: widget.panels.length + 1,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            mainAxisSpacing: 12,
            crossAxisSpacing: 10,
            childAspectRatio: 0.62,
          ),
          itemBuilder: (_, idx) {
            if (idx == widget.panels.length) {
              return InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: widget.onOpenAddPicker,
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.02),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white24),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const CircleAvatar(
                        radius: 20,
                        backgroundColor: Color(0x33F59E0B),
                        child: Icon(Icons.add, color: Color(0xFFFCD34D)),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        s.tr('Add Slide', 'Tambah Slide'),
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }

            final panel = widget.panels[idx];
            final isCurrent = idx == widget.selectedIdx;
            final pickPos = _selectedOrder.indexOf(idx);
            final isPicked = pickPos >= 0;
            final isOverflow = idx >= safeTarget;
            final doc =
                (panel['doc_json'] as Map?)?.cast<String, dynamic>() ?? const {};

            return Column(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () {
                      if (_selectMode) {
                        setState(() {
                          if (isPicked) {
                            _selectedOrder.remove(idx);
                          } else {
                            _selectedOrder.add(idx);
                          }
                        });
                      } else {
                        widget.onSelectSlide(idx);
                      }
                    },
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0C0E14),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              width: isPicked || isCurrent ? 2 : 1,
                              color: isPicked
                                  ? const Color(0xFFF59E0B)
                                  : isCurrent
                                  ? const Color(0xFFF43F5E)
                                  : isOverflow
                                  ? const Color(0x88F59E0B)
                                  : Colors.white12,
                            ),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(11),
                            child: IgnorePointer(
                              child: FittedBox(
                                fit: BoxFit.cover,
                                alignment: Alignment.topCenter,
                                child: ClassicSlideCanvas(
                                  mode: (panel['mode'] ?? 'chat').toString(),
                                  skin: (panel['skin'] ?? 'whatsapp').toString(),
                                  theme: (panel['theme'] ?? 'light').toString(),
                                  aspectRatio: widget.aspectRatio,
                                  watermarkText: widget.watermarkText,
                                  defaultWaWallpaperUrl:
                                      widget.defaultWaWallpaperUrl,
                                  emojiStyle: widget.emojiStyle,
                                  slideNumber: idx + 1,
                                  cast: widget.cast,
                                  docJson: doc,
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          top: 5,
                          right: 5,
                          child: _selectMode
                              ? Container(
                                  width: 24,
                                  height: 24,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: isPicked
                                        ? const Color(0xFFF59E0B)
                                        : Colors.black54,
                                    shape: BoxShape.circle,
                                    border: Border.all(color: Colors.white54),
                                  ),
                                  child: Text(
                                    isPicked ? '${pickPos + 1}' : '',
                                    style: const TextStyle(
                                      color: Color(0xFF0F172A),
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                )
                              : GestureDetector(
                                  onTap: () => widget.onDeleteSlide(idx),
                                  child: Container(
                                    width: 24,
                                    height: 24,
                                    decoration: const BoxDecoration(
                                      color: Color(0xFFE11D48),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.close,
                                      size: 14,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                        ),
                        if (isOverflow)
                          Positioned(
                            left: 5,
                            bottom: 5,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xE6F59E0B),
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text(
                                s.tr('Overflow', 'Kelebihan'),
                                style: const TextStyle(
                                  color: Color(0xFF0F172A),
                                  fontSize: 9,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '${idx + 1} · ${_shortLabel(panel, s)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (_previewSnippet(panel).isNotEmpty)
                  Text(
                    _previewSnippet(panel),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white38,
                      fontSize: 10,
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}
