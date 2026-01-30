import 'package:flutter/material.dart';
import 'package:au_reader/core/l10n/app_strings.dart';
import 'package:au_reader/features/author/studio/classic_slide_canvas.dart';
import 'package:au_reader/features/author/studio/classic_studio_logic.dart';
import 'package:au_reader/features/author/studio/classic_fase5_reader_logic.dart';

/// Modal / embedded Reader Preview (Test Read) showing authors the exact
/// reader swipe experience before publishing, with jump-to-edit actions.
class ClassicQcCarouselPreviewSheet extends StatefulWidget {
  final String title;
  final String aspectRatio;
  final String watermarkText;
  final String? defaultWaWallpaperUrl;
  final String emojiStyle;
  final List<Map<String, dynamic>> panels;
  final List<ClassicCastMember> cast;
  final void Function(int slideIndex)? onEditSlide;
  final void Function(int slideIndex)? onInsertAfter;

  const ClassicQcCarouselPreviewSheet({
    super.key,
    required this.title,
    required this.aspectRatio,
    this.watermarkText = 'Altverse · Cerita Fiksi',
    this.defaultWaWallpaperUrl,
    this.emojiStyle = 'native',
    required this.panels,
    required this.cast,
    this.onEditSlide,
    this.onInsertAfter,
  });

  @override
  State<ClassicQcCarouselPreviewSheet> createState() =>
      _ClassicQcCarouselPreviewSheetState();
}

class _ClassicQcCarouselPreviewSheetState
    extends State<ClassicQcCarouselPreviewSheet> {
  late final PageController _pageController;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _jumpTo(int target) {
    final safe = clampCarouselIndex(target, widget.panels.length);
    _pageController.animateToPage(
      safe,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final total = widget.panels.length;
    if (total == 0) {
      return Center(
        child: Text(
          s.tr(
            'No slides to preview yet.',
            'Belum ada slide untuk dipratinjau.',
          ),
          style: const TextStyle(color: Colors.white70),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    Text(
                      s.tr(
                        'Reader Preview (Test Read)',
                        'Pratinjau Pembaca (Coba Baca)',
                      ),
                      style: const TextStyle(
                        color: Colors.white60,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white10,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${_index + 1} / $total',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                onPressed: () => Navigator.maybePop(context),
                icon: const Icon(Icons.close_rounded, color: Colors.white),
                tooltip: s.tr('Close Preview', 'Tutup Pratinjau'),
              ),
            ],
          ),
        ),
        Expanded(
          child: PageView.builder(
            controller: _pageController,
            itemCount: total,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder: (context, idx) {
              final p = widget.panels[idx];
              final doc = p['doc_json'] is Map
                  ? Map<String, dynamic>.from(p['doc_json'] as Map)
                  : <String, dynamic>{};
              final mode = (p['mode'] ?? 'chat').toString();
              final skin = (p['skin'] ?? 'wa_ios').toString();
              final theme = (p['theme'] ?? 'dark').toString();
              return Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: ClassicSlideCanvas(
                    mode: mode,
                    skin: skin,
                    theme: theme,
                    aspectRatio: (p['aspect_ratio'] ?? widget.aspectRatio).toString(),
                    watermarkText: widget.watermarkText,
                    defaultWaWallpaperUrl: widget.defaultWaWallpaperUrl,
                    emojiStyle: widget.emojiStyle,
                    slideNumber: idx + 1,
                    cast: widget.cast,
                    docJson: doc,
                  ),
                ),
              );
            },
          ),
        ),
        if (widget.onEditSlide != null || widget.onInsertAfter != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                if (widget.onEditSlide != null)
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.maybePop(context);
                      widget.onEditSlide!(_index);
                    },
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: Text(
                      s.tr('Edit this slide', 'Edit slide ini'),
                    ),
                  ),
                if (widget.onInsertAfter != null)
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.maybePop(context);
                      widget.onInsertAfter!(_index);
                    },
                    icon: const Icon(Icons.add_circle_outline, size: 16),
                    label: Text(
                      s.tr('Insert slide after', 'Sisip slide setelah ini'),
                    ),
                  ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              OutlinedButton.icon(
                onPressed: _index > 0 ? () => _jumpTo(_index - 1) : null,
                icon: const Icon(Icons.chevron_left_rounded, size: 18),
                label: Text(s.tr('Previous', 'Sebelumnya')),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(
                  total > 10 ? 10 : total,
                  (i) => GestureDetector(
                    onTap: () => _jumpTo(i),
                    child: Container(
                      width: i == _index ? 14 : 6,
                      height: 6,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      decoration: BoxDecoration(
                        color: i == _index ? const Color(0xFFF59E0B) : Colors.white24,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: _index < total - 1 ? () => _jumpTo(_index + 1) : null,
                icon: const Icon(Icons.chevron_right_rounded, size: 18),
                label: Text(s.tr('Next', 'Berikutnya')),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Separate pure helper re-exporter or entry point kept clean for unit tests.
class ClassicCarouselNavHint {
  static int clamped(int idx, int len) =>
      clampCarouselIndex(idx, len);
}
