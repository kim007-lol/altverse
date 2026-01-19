import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/pop_panel.dart';
import '../../shared/widgets/language_selector_sheet.dart';

/// Layar Onboarding Interaktif untuk pengguna baru.
///
/// Dirancang se-interaktif mungkin dengan 3 slide interaktif:
///   1. Pemilih Genre Interaktif (Playground Genre)
///   2. Simulasi Tip Koin ke Author (Interactive Tip Jar)
///   3. Showcase Lencana & Quest Gamifikasi
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  // ─── State Interaktif Slide 1: Genre Playground ───
  final Set<String> _selectedGenres = {'Fantasy', 'Romance'};
  final List<Map<String, dynamic>> _genreList = [
    {'name': 'Fantasy', 'icon': Icons.auto_awesome_rounded},
    {'name': 'Romance', 'icon': Icons.favorite_rounded},
    {'name': 'Action', 'icon': Icons.bolt_rounded},
    {'name': 'Sci-Fi', 'icon': Icons.rocket_launch_rounded},
    {'name': 'Mystery', 'icon': Icons.search_rounded},
    {'name': 'Drama', 'icon': Icons.theater_comedy_rounded},
  ];

  // ─── State Interaktif Slide 2: Interactive Tip Jar ───
  int _tipCoins = 20;

  // ─── State Interaktif Slide 3: Badge Showcase ───
  int _selectedBadgeIndex = 0;
  List<Map<String, dynamic>> _badgeShowcase(AppStrings s) => [
    {
      'name': 'First Fan',
      'icon': Icons.star_rounded,
      'desc': s.tr(
        'Awarded when you become the first supporter of an AU story!',
        'Diberikan saat kamu menjadi pendukung pertama sebuah kisah AU!',
      ),
    },
    {
      'name': 'Avid Reader',
      'icon': Icons.menu_book_rounded,
      'desc': s.tr(
        'Finish reading 5 AU episodes in a single day.',
        'Selesaikan membaca 5 episode AU dalam satu hari.',
      ),
    },
    {
      'name': 'Patron Creator',
      'icon': Icons.monetization_on_rounded,
      'desc': s.tr(
        'Send coin tips to appreciate your favorite author\'s hard work.',
        'Kirimkan tip koin untuk mengapresiasi kerja keras author.',
      ),
    },
  ];

  Future<void> _completeOnboarding({String destination = '/register'}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('onboarding_completed', true);
    if (!mounted) return;
    context.go(destination);
  }

  void _nextPage() {
    if (_currentPage < 2) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    } else {
      _completeOnboarding();
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final s = context.strings;

    return Scaffold(
      backgroundColor: tokens.background,
      body: SafeArea(
        child: Column(
          children: [
            // ─── Top Header (Logo + Skip) ───
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: tokens.accent,
                          borderRadius: BorderRadius.circular(tokens.controlRadius),
                          border: Border.all(color: tokens.border, width: tokens.borderWidth),
                        ),
                        child: Icon(
                          Icons.auto_stories_rounded,
                          size: 18,
                          color: AppTheme.onColor(tokens.accent),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'ALTVERSE',
                        style: AppTheme.fontDisplay(
                          context,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                          color: tokens.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const LanguagePillButton(),
                      const SizedBox(width: 6),
                      TextButton(
                        onPressed: () => _completeOnboarding(destination: '/login'),
                        style: TextButton.styleFrom(
                          foregroundColor: tokens.textSecondary,
                        ),
                        child: Text(
                          s.onboardingSkip,
                          style: AppTheme.fontBody(
                            context,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: tokens.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // ─── Carousel Content ───
            Expanded(
              child: PageView(
                controller: _pageController,
                onPageChanged: (idx) => setState(() => _currentPage = idx),
                children: [
                  _buildSlide1Genres(tokens, s),
                  _buildSlide2TipJar(tokens, s),
                  _buildSlide3Badges(tokens, s),
                ],
              ),
            ),

            // ─── Bottom Navigation Area ───
            Container(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
              decoration: BoxDecoration(
                color: tokens.surface,
                border: Border(
                  top: BorderSide(
                    color: tokens.border.withAlpha(50),
                    width: tokens.borderWidth,
                  ),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Page Dots Indicator
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(3, (idx) {
                      final isActive = _currentPage == idx;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        height: 8,
                        width: isActive ? 24 : 8,
                        decoration: BoxDecoration(
                          color: isActive ? tokens.accent : tokens.border.withAlpha(80),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(
                            color: tokens.border,
                            width: tokens.borderWidth,
                          ),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 18),

                  // Action Buttons
                  Row(
                    children: [
                      if (_currentPage > 0) ...[
                        Expanded(
                          flex: 1,
                          child: PopButton(
                            text: s.back,
                            backgroundColor: tokens.surfaceAlt,
                            foregroundColor: tokens.textPrimary,
                            height: 48,
                            onPressed: () {
                              _pageController.previousPage(
                                duration: const Duration(milliseconds: 300),
                                curve: Curves.easeIn,
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        flex: 2,
                        child: PopButton(
                          text: _currentPage == 2
                              ? s.tr('Start Adventure', 'Mulai Petualangan')
                              : s.tr('Continue', 'Lanjutkan'),
                          icon: _currentPage == 2 ? Icons.rocket_launch_rounded : Icons.arrow_forward_rounded,
                          height: 48,
                          onPressed: _nextPage,
                        ),
                      ),
                    ],
                  ),
                  if (_currentPage == 2) ...[
                    const SizedBox(height: 10),
                    TextButton(
                      onPressed: () => _completeOnboarding(destination: '/login'),
                      child: Text(
                        s.tr('Already have an account? Sign In', 'Sudah punya akun? Login'),
                        style: AppTheme.fontBody(
                          context,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: tokens.accent,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── SLIDE 1: Interactive Genre Playground ───
  Widget _buildSlide1Genres(AppThemeTokens tokens, AppStrings s) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      child: Column(
        children: [
          PopTag(
            label: s.tr('Limitless Exploration', 'Eksplorasi Tanpa Batas'),
            backgroundColor: tokens.accentSecondary,
            textColor: tokens.textPrimary,
          ),
          const SizedBox(height: 12),
          Text(
            s.tr('Explore Diverse AU Universes', 'Jelajahi Beragam Semesta AU'),
            style: AppTheme.fontDisplay(
              context,
              fontSize: 24,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
              color: tokens.textPrimary,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            s.tr(
              'Tap your favorite genres below to preview story personalization:',
              'Ketuk genre yang kamu sukai di bawah ini untuk menguji personalisasi cerita:',
            ),
            style: AppTheme.fontBody(
              context,
              fontSize: 13,
              color: tokens.textSecondary,
              height: 1.4,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),

          // Interactive Genre Card Stack
          PopPanel(
            color: tokens.surface,
            borderRadius: tokens.cardRadius + 4,
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      s.tr('Pick Favorite Genres:', 'Pilih Genre Favorit:'),
                      style: AppTheme.fontDisplay(
                        context,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: tokens.textPrimary,
                      ),
                    ),
                    PopTag(
                      label: s.tr(
                        '${_selectedGenres.length} Selected',
                        '${_selectedGenres.length} Terpilih',
                      ),
                      backgroundColor: tokens.accent.withAlpha(40),
                      textColor: tokens.accent,
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Wrap of interactive chips
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: _genreList.map((g) {
                    final name = g['name'] as String;
                    final icon = g['icon'] as IconData;
                    final isSelected = _selectedGenres.contains(name);

                    return GestureDetector(
                      onTap: () {
                        setState(() {
                          if (isSelected) {
                            if (_selectedGenres.length > 1) {
                              _selectedGenres.remove(name);
                            }
                          } else {
                            _selectedGenres.add(name);
                          }
                        });
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: isSelected ? tokens.accent : tokens.surfaceAlt,
                          borderRadius: BorderRadius.circular(tokens.controlRadius),
                          border: Border.all(
                            color: isSelected ? tokens.border : tokens.border.withAlpha(80),
                            width: tokens.borderWidth,
                          ),
                          boxShadow: (isSelected && tokens.hardShadow)
                              ? [
                                  BoxShadow(
                                    color: tokens.border,
                                    offset: const Offset(2.5, 2.5),
                                    blurRadius: 0,
                                  ),
                                ]
                              : null,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              icon,
                              size: 16,
                              color: isSelected ? AppTheme.onColor(tokens.accent) : tokens.textPrimary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              name,
                              style: AppTheme.fontDisplay(
                                context,
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: isSelected ? AppTheme.onColor(tokens.accent) : tokens.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ─── SLIDE 2: Interactive Tip Jar Demo ───
  Widget _buildSlide2TipJar(AppThemeTokens tokens, AppStrings s) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      child: Column(
        children: [
          PopTag(
            label: s.tr('Appreciation & Community', 'Apresiasi & Komunitas'),
            backgroundColor: tokens.accentSecondary,
            textColor: tokens.textPrimary,
          ),
          const SizedBox(height: 12),
          Text(
            s.tr('Support Your Favorite Authors', 'Dukung Author Favoritmu'),
            style: AppTheme.fontDisplay(
              context,
              fontSize: 24,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
              color: tokens.textPrimary,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            s.tr(
              'Send tips directly to your favorite authors and support their best stories!',
              'Beri tip langsung ke author favoritmu dan apresiasi karya hebat mereka agar terus bersemangat menciptakan cerita terbaik!',
            ),
            style: AppTheme.fontBody(
              context,
              fontSize: 13,
              color: tokens.textSecondary,
              height: 1.4,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),

          // Interactive Coin Box
          PopPanel(
            color: tokens.surface,
            borderRadius: tokens.cardRadius + 4,
            padding: const EdgeInsets.all(22),
            child: Column(
              children: [
                // Animated Tip Jar
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: tokens.surfaceAlt,
                    shape: BoxShape.circle,
                    border: Border.all(color: tokens.border, width: tokens.borderWidth),
                  ),
                  child: Icon(
                    Icons.savings_rounded,
                    size: 48,
                    color: tokens.accent,
                  ),
                ),
                const SizedBox(height: 14),

                Text(
                  s.tr('Tip Coins Collected:', 'Koin Tip Terkumpul:'),
                  style: AppTheme.fontBody(
                    context,
                    fontSize: 13,
                    color: tokens.textSecondary,
                  ),
                ),
                const SizedBox(height: 4),

                // Animated counter
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.monetization_on_rounded, size: 28, color: tokens.accentSecondary),
                    const SizedBox(width: 8),
                    Text(
                      s.tr('$_tipCoins COINS', '$_tipCoins KOIN'),
                      style: AppTheme.fontDisplay(
                        context,
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        color: tokens.textPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                // Tap to Tip Button
                PopButton(
                  text: s.tr('Tap to Send Tip (+10)', 'Ketuk untuk Kirim Tip (+10)'),
                  icon: Icons.add_circle_outline_rounded,
                  backgroundColor: tokens.accentSecondary,
                  foregroundColor: tokens.textPrimary,
                  height: 44,
                  onPressed: () {
                    setState(() => _tipCoins += 10);
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ─── SLIDE 3: Interactive Badge Showcase ───
  Widget _buildSlide3Badges(AppThemeTokens tokens, AppStrings s) {
    final badges = _badgeShowcase(s);
    final activeBadge = badges[_selectedBadgeIndex];

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      child: Column(
        children: [
          PopTag(
            label: s.tr('Fun Gamification', 'Gamifikasi Seru'),
            backgroundColor: tokens.accentSecondary,
            textColor: tokens.textPrimary,
          ),
          const SizedBox(height: 12),
          Text(
            s.tr('Collect Badges & Level Up', 'Koleksi Lencana & Naikkan Level'),
            style: AppTheme.fontDisplay(
              context,
              fontSize: 24,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
              color: tokens.textPrimary,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            s.tr(
              'Complete daily quests, climb the seasonal leaderboard, and showcase prestigious badges on your profile!',
              'Selesaikan quest harian, puncaki leaderboard musim, dan pamerkan lencana prestisius di profilmu!',
            ),
            style: AppTheme.fontBody(
              context,
              fontSize: 13,
              color: tokens.textSecondary,
              height: 1.4,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),

          // Interactive Trophy Case
          PopPanel(
            color: tokens.surface,
            borderRadius: tokens.cardRadius + 4,
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                // 3 Selectable Badges Row
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: List.generate(badges.length, (idx) {
                    final item = badges[idx];
                    final isSelected = _selectedBadgeIndex == idx;

                    return GestureDetector(
                      onTap: () => setState(() => _selectedBadgeIndex = idx),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: isSelected ? tokens.accent : tokens.surfaceAlt,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isSelected ? tokens.border : tokens.border.withAlpha(80),
                            width: isSelected ? tokens.borderWidth + 1 : tokens.borderWidth,
                          ),
                          boxShadow: (isSelected && tokens.hardShadow)
                              ? [
                                  BoxShadow(
                                    color: tokens.border,
                                    offset: const Offset(3, 3),
                                    blurRadius: 0,
                                  ),
                                ]
                              : null,
                        ),
                        child: Icon(
                          item['icon'] as IconData,
                          size: 30,
                          color: isSelected ? AppTheme.onColor(tokens.accent) : tokens.textPrimary,
                        ),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 20),

                // Active Badge Info Card
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: tokens.surfaceAlt.withAlpha(90),
                    borderRadius: BorderRadius.circular(tokens.controlRadius),
                    border: Border.all(color: tokens.border.withAlpha(50), width: tokens.borderWidth),
                  ),
                  child: Column(
                    children: [
                      Text(
                        activeBadge['name'] as String,
                        style: AppTheme.fontDisplay(
                          context,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: tokens.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        activeBadge['desc'] as String,
                        style: AppTheme.fontBody(
                          context,
                          fontSize: 12,
                          color: tokens.textSecondary,
                          height: 1.35,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
