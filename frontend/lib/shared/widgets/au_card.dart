import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/pop_panel.dart';

/// Reusable Series Card widget used across Home, Search, Library screens.
/// Styled according to the Neo-Brutalist Comic / Pop Panel design system.
class SeriesCard extends StatelessWidget {
  final String title;
  final String author;
  final String coverUrl;
  final String auType;
  final int lastEpisodeNumber;
  final List<String> genres;
  final VoidCallback? onTap;
  final VoidCallback? onReadTap;

  const SeriesCard({
    super.key,
    required this.title,
    required this.author,
    this.coverUrl = '',
    this.auType = 'classic',
    this.lastEpisodeNumber = 0,
    this.genres = const [],
    this.onTap,
    this.onReadTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final isModern = auType.toLowerCase() == 'modern';

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 160,
        margin: const EdgeInsets.only(right: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            PopPanel(
              borderRadius: tokens.cardRadius,
              padding: EdgeInsets.zero,
              shadowOffset: const Offset(3, 3),
              borderWidth: tokens.borderWidth,
              backgroundColor: tokens.surface,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(tokens.cardRadius - 1),
                child: SizedBox(
                  height: 220,
                  width: 160,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Container(
                        color: tokens.surfaceSecondary,
                        child: coverUrl.isNotEmpty
                            ? CachedNetworkImage(
                                imageUrl: coverUrl,
                                memCacheWidth: 400,
                                fit: BoxFit.cover,
                                errorWidget: (context, url, error) =>
                                    _placeholder(tokens),
                              )
                            : _placeholder(tokens),
                      ),
                      Positioned(
                        top: 6,
                        left: 6,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            PopTag(
                              label: isModern ? 'AU MODERN' : 'AU KLASIK',
                              icon: isModern ? Icons.smartphone_rounded : Icons.forum_outlined,
                              backgroundColor: isModern ? tokens.accent : tokens.surface.withAlpha(235),
                              textColor: isModern ? Colors.white : tokens.textPrimary,
                              fontSize: 8.5,
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            ),
                            if (lastEpisodeNumber > 0) ...[
                              const SizedBox(height: 3),
                              PopTag(
                                label: 'UP • EP. $lastEpisodeNumber',
                                fontSize: 7.5,
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                backgroundColor: tokens.accent,
                                textColor: Colors.white,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: tokens.displayFamily,
                fontWeight: FontWeight.w700,
                fontSize: 14,
                color: tokens.textPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              author,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                color: tokens.textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
            if (genres.isNotEmpty) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: genres
                    .take(2)
                    .map(
                      (g) => PopTag(
                        label: g,
                        isAccent: false,
                        fontSize: 10,
                      ),
                    )
                    .toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _placeholder(AppThemeTokens tokens) {
    return Center(
      child: Icon(
        Icons.auto_stories_rounded,
        size: 44,
        color: tokens.textSecondary.withValues(alpha: 0.4),
      ),
    );
  }
}

/// Horizontal list Series card used for FYP and library sections.
/// Styled according to the Neo-Brutalist Comic / Pop Panel design system.
class SeriesListCard extends StatelessWidget {
  final String title;
  final String author;
  final String coverUrl;
  final List<String> genres;
  final String? subtitle;
  final VoidCallback? onTap;

  const SeriesListCard({
    super.key,
    required this.title,
    required this.author,
    this.coverUrl = '',
    this.genres = const [],
    this.subtitle,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: PopPanel(
        onTap: onTap,
        padding: const EdgeInsets.all(10),
        borderRadius: tokens.cardRadius,
        shadowOffset: const Offset(3, 3),
        borderWidth: tokens.borderWidth,
        backgroundColor: tokens.surface,
        child: Row(
          children: [
            // Cover thumbnail with comic border
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(tokens.buttonRadius),
                border: Border.all(
                  color: tokens.border,
                  width: tokens.borderWidth,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(tokens.buttonRadius - 1),
                child: Container(
                  height: 80,
                  width: 60,
                  color: tokens.surfaceSecondary,
                  child: coverUrl.isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: coverUrl,
                          memCacheWidth: 200,
                          fit: BoxFit.cover,
                          errorWidget: (context, url, error) => Icon(
                            Icons.auto_stories_rounded,
                            color: tokens.textSecondary.withValues(alpha: 0.5),
                          ),
                        )
                      : Icon(
                          Icons.auto_stories_rounded,
                          color: tokens.textSecondary.withValues(alpha: 0.5),
                        ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: tokens.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    author,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: tokens.textSecondary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      subtitle!,
                      style: TextStyle(
                        fontSize: 11,
                        color: tokens.textSecondary.withValues(alpha: 0.8),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                  if (genres.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 4,
                      children: genres
                          .take(3)
                          .map(
                            (g) => PopTag(
                              label: g,
                              fontSize: 9,
                              isAccent: false,
                            ),
                          )
                          .toList(),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: tokens.surfaceSecondary,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: tokens.border,
                  width: 1.5,
                ),
              ),
              child: Icon(
                Icons.arrow_forward_rounded,
                size: 16,
                color: tokens.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
