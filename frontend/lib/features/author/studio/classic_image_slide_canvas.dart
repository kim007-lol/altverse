import 'package:flutter/material.dart';

import '../../../core/services/api_service.dart';
import 'classic_canvas_chrome.dart';
import 'classic_panel_tokens.dart';
import 'classic_studio_logic.dart';

class ClassicImageSlideCanvas extends StatelessWidget {
  const ClassicImageSlideCanvas({
    super.key,
    required this.skin,
    required this.docJson,
    this.theme = 'dark',
    this.aspectRatio = '4:5',
    this.watermarkText,
    this.slideNumber,
  });

  final String skin;
  final Map<String, dynamic> docJson;
  final String theme;
  final String aspectRatio;
  final String? watermarkText;
  final int? slideNumber;

  ColorFilter? _effectColorFilter(String effect) {
    switch (effect) {
      case 'flashback_sepia':
        return const ColorFilter.matrix([
          0.393, 0.769, 0.189, 0, 0,
          0.349, 0.686, 0.168, 0, 0,
          0.272, 0.534, 0.131, 0, 0,
          0, 0, 0, 1, 0,
        ]);
      case 'cold_blue':
        return const ColorFilter.matrix([
          0.86, 0, 0, 0, -4,
          0, 0.94, 0, 0, 4,
          0, 0, 1.16, 0, 14,
          0, 0, 0, 1, 0,
        ]);
      case 'film_grain':
        return const ColorFilter.matrix([
          1.08, 0.04, 0.04, 0, -10,
          0.04, 1.06, 0.04, 0, -10,
          0.04, 0.04, 1.02, 0, -8,
          0, 0, 0, 1, 0,
        ]);
      default:
        return null;
    }
  }

  String _resolveUrl(String raw) {
    if (raw.isEmpty) return '';
    if (raw.startsWith('http://') || raw.startsWith('https://')) return raw;
    return ApiService.getImageUrl(raw);
  }

  Widget _buildFilteredImage(
    String rawUrl,
    String effect, {
    Map<String, double>? crop,
  }) {
    final resolved = _resolveUrl(rawUrl);
    if (resolved.isEmpty) {
      return Container(
        color: const Color(0xFF151923),
        alignment: Alignment.center,
        child: const Icon(
          Icons.photo_library_outlined,
          size: 48,
          color: Colors.white30,
        ),
      );
    }

    final c = crop ?? const {'x': 0.0, 'y': 0.0, 'zoom': 1.0};
    final zoom = (c['zoom'] ?? 1.0).clamp(1.0, 3.0);
    final dx = (c['x'] ?? 0.0) * 140.0;
    final dy = (c['y'] ?? 0.0) * 140.0;

    Widget img = Image.network(
      resolved,
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      errorBuilder: (_, _, _) => Container(
        color: const Color(0xFF151923),
        alignment: Alignment.center,
        child: const Icon(
          Icons.broken_image_outlined,
          size: 40,
          color: Colors.white38,
        ),
      ),
    );

    if (zoom != 1.0 || dx != 0.0 || dy != 0.0) {
      img = ClipRect(
        child: Transform.translate(
          offset: Offset(dx, dy),
          child: Transform.scale(
            scale: zoom,
            child: img,
          ),
        ),
      );
    }

    final filter = _effectColorFilter(effect);
    if (filter != null) {
      img = ColorFiltered(colorFilter: filter, child: img);
    }
    return img;
  }

  @override
  Widget build(BuildContext context) {
    final spec = ClassicPanelTokens.ratioSpec(aspectRatio);
    final normSkin = ClassicStudioLogic.normalizeImageSkin(skin);
    final doc = ClassicStudioLogic.extractImageSlideDoc(docJson);
    final effect = (doc['effect'] ?? 'none').toString();
    final crop = (doc['crop'] as Map<String, double>?) ??
        const {'x': 0.0, 'y': 0.0, 'zoom': 1.0};
    final rawWatermark =
        (docJson['watermarkText'] ?? watermarkText ?? '').toString();

    return Container(
      width: spec.logicalWidth.toDouble(),
      height: spec.logicalHeight.toDouble(),
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(
        color: const Color(0xFF0E1118),
        borderRadius: BorderRadius.circular(20),
      ),
      child: DefaultTextStyle.merge(
        style: const TextStyle(fontFamily: ClassicPanelTokens.fontFamily),
        child: normSkin == 'cover_title'
            ? _buildCoverCard(doc, effect, crop, rawWatermark)
            : normSkin == 'photo_collage'
                ? _buildCollage(doc, effect, rawWatermark)
                : _buildUploadPhoto(doc, effect, crop, rawWatermark),
      ),
    );
  }

  Widget _buildCoverCard(
    Map<String, dynamic> doc,
    String effect,
    Map<String, double> crop,
    String rawWatermark,
  ) {
    final imageUrl = (doc['imageUrl'] ?? '').toString();
    final partLabel = (doc['partLabel'] ?? 'PART 01').toString();
    final title = (doc['title'] ?? 'Judul Episode').toString();
    final subtitle = (doc['subtitle'] ?? '').toString();

    return Stack(
      fit: StackFit.expand,
      children: [
        if (imageUrl.isNotEmpty)
          _buildFilteredImage(imageUrl, effect, crop: crop)
        else
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFF172554),
                  Color(0xFF0F172A),
                  Color(0xFF1E1B4B),
                ],
              ),
            ),
          ),
        Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.black.withValues(alpha: 0.28),
                Colors.black.withValues(alpha: 0.45),
                Colors.black.withValues(alpha: 0.85),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            ClassicPanelTokens.safeInset,
            32,
            ClassicPanelTokens.safeInset,
            14,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (partLabel.isNotEmpty)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFF38BDF8).withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: const Color(0xFF38BDF8).withValues(alpha: 0.55),
                    ),
                  ),
                  child: Text(
                    partLabel,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.5,
                      color: Color(0xFFE0F2FE),
                    ),
                  ),
                ),
              const Spacer(),
              if (title.isNotEmpty)
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                    height: 1.15,
                    color: Colors.white,
                  ),
                ),
              if (subtitle.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.4,
                    color: Colors.white.withValues(alpha: 0.82),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              ClassicSlideWatermarkBar(
                watermarkText: rawWatermark,
                textColor: Colors.white,
                slideNumber: slideNumber,
                hideWatermark: doc['showWatermark'] == false,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCollage(
    Map<String, dynamic> doc,
    String effect,
    String rawWatermark,
  ) {
    final layout = (doc['collageLayout'] ?? '2_h').toString();
    final photos = (doc['photos'] as List?)?.cast<String>() ?? const <String>[];
    final caption = (doc['caption'] ?? '').toString();

    Widget slot(int idx) {
      final url = idx < photos.length ? photos[idx] : '';
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: _buildFilteredImage(url, effect),
      );
    }

    Widget grid;
    if (layout == '2_v') {
      grid = Column(
        children: [
          Expanded(child: slot(0)),
          const SizedBox(height: 6),
          Expanded(child: slot(1)),
        ],
      );
    } else if (layout == '3_grid') {
      grid = Column(
        children: [
          Expanded(flex: 5, child: slot(0)),
          const SizedBox(height: 6),
          Expanded(
            flex: 4,
            child: Row(
              children: [
                Expanded(child: slot(1)),
                const SizedBox(width: 6),
                Expanded(child: slot(2)),
              ],
            ),
          ),
        ],
      );
    } else if (layout == '4_grid') {
      grid = Column(
        children: [
          Expanded(
            child: Row(
              children: [
                Expanded(child: slot(0)),
                const SizedBox(width: 6),
                Expanded(child: slot(1)),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: Row(
              children: [
                Expanded(child: slot(2)),
                const SizedBox(width: 6),
                Expanded(child: slot(3)),
              ],
            ),
          ),
        ],
      );
    } else {
      grid = Row(
        children: [
          Expanded(child: slot(0)),
          const SizedBox(width: 6),
          Expanded(child: slot(1)),
        ],
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
      child: Column(
        children: [
          Expanded(child: grid),
          if (caption.isNotEmpty) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                caption,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
          ClassicSlideWatermarkBar(
            watermarkText: rawWatermark,
            textColor: Colors.white,
            slideNumber: slideNumber,
            hideWatermark: doc['showWatermark'] == false,
          ),
        ],
      ),
    );
  }

  Widget _buildUploadPhoto(
    Map<String, dynamic> doc,
    String effect,
    Map<String, double> crop,
    String rawWatermark,
  ) {
    final imageUrl = (doc['imageUrl'] ?? '').toString();
    final caption = (doc['caption'] ?? '').toString();

    return Stack(
      fit: StackFit.expand,
      children: [
        _buildFilteredImage(imageUrl, effect, crop: crop),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
            padding: const EdgeInsets.fromLTRB(18, 28, 18, 12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.transparent,
                  Colors.black.withValues(alpha: 0.78),
                ],
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (caption.isNotEmpty) ...[
                  Text(
                    caption,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                ClassicSlideWatermarkBar(
                  watermarkText: rawWatermark,
                  textColor: Colors.white,
                  slideNumber: slideNumber,
                  hideWatermark: doc['showWatermark'] == false,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

