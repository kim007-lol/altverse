import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/routing/classic_playground_route.dart';
import '../../../core/services/auth_provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/pop_panel.dart';

/// Ditampilkan setelah login/register pertama jika pengguna perlu memilih peran awal.
class RoleChoiceScreen extends StatefulWidget {
  const RoleChoiceScreen({super.key});

  @override
  State<RoleChoiceScreen> createState() => _RoleChoiceScreenState();
}

class _RoleChoiceScreenState extends State<RoleChoiceScreen>
    with SingleTickerProviderStateMixin {
  String? _selected; // 'reader' or 'author'
  bool _isLoading = false;
  late AnimationController _animCtrl;
  late Animation<double> _fadeAnim;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _fadeAnim = CurvedAnimation(parent: _animCtrl, curve: Curves.easeOut);
    _animCtrl.forward();
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    super.dispose();
  }

  Future<void> _continue() async {
    if (_selected == null) return;
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final route = GoRouterState.of(context).uri;

    if (_selected == 'reader') {
      setState(() => _isLoading = true);
      final ok = await auth.switchRole(role: 'reader');
      if (mounted) {
        setState(() => _isLoading = false);
        if (ok) {
          context.go(
            returnsToClassicPlayground(route) ? classicPlaygroundPath : '/home',
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                auth.errorMessage ??
                    context.strings.tr(
                      'Failed to save role selection',
                      'Gagal menyimpan pilihan peran',
                    ),
              ),
              backgroundColor: AppTheme.errorColor,
            ),
          );
        }
      }
    } else {
      // Author -> enter author onboarding screen
      if (mounted) {
        context.go(keepClassicPlaygroundReturn('/author-onboarding', route));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppTheme.tokensOf(context);
    final s = context.strings;

    return Scaffold(
      backgroundColor: tokens.background,
      body: SafeArea(
        child: FadeTransition(
          opacity: _fadeAnim,
          child: LayoutBuilder(builder: (context, constraints) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: IntrinsicHeight(child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
              children: [
                const Spacer(flex: 2),

                // Icon Box Header
                Center(
                  child: PopPanel(
                    color: tokens.accentSecondary,
                    borderRadius: 20,
                    padding: const EdgeInsets.all(18),
                    shadowOffset: const Offset(4, 4),
                    child: Icon(
                      Icons.auto_stories_rounded,
                      size: 42,
                      color: tokens.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                Text(
                  s.tr('Choose Your Adventure', 'Pilih Petualanganmu'),
                  style: TextStyle(
                    fontFamily: tokens.displayFamily,
                    fontWeight: FontWeight.w800,
                    fontSize: 26,
                    color: tokens.textPrimary,
                    letterSpacing: -0.5,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  s.roleChoiceSubtitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AppTheme.bodyFontFamily,
                    fontSize: 13,
                    color: tokens.textSecondary,
                    height: 1.45,
                  ),
                ),

                const Spacer(),

                // Reader Card
                _RoleChoiceTile(
                  icon: Icons.menu_book_rounded,
                  title: s.tr('Reader', 'Reader (Pembaca)'),
                  subtitle: s.tr(
                    'Explore thousands of interactive AU stories, support creators, and earn coins & badges from daily missions.',
                    'Jelajahi ribuan kisah AU favorit, dukung kreator, kumpulkan koin & badge dari misi harian.',
                  ),
                  isSelected: _selected == 'reader',
                  tokens: tokens,
                  onTap: () => setState(() => _selected = 'reader'),
                ),

                const SizedBox(height: 16),

                // Author Card
                _RoleChoiceTile(
                  icon: Icons.draw_rounded,
                  title: s.tr('Author (Creator)', 'Author (Kreator)'),
                  subtitle: s.tr(
                    'Publish your AU Classic or Modern Phone stories, grow a loyal reader community, and earn direct reader support.',
                    'Publikasikan karya AU Classic atau Modern Phone milikmu, bangun komunitas pembaca setia, dan raih apresiasi serta dukungan dari setiap pembaca setia.',
                  ),
                  isSelected: _selected == 'author',
                  tokens: tokens,
                  onTap: () => setState(() => _selected = 'author'),
                ),

                const Spacer(flex: 2),

                // Continue Button
                PopButton(
                  onPressed: _selected != null && !_isLoading ? _continue : null,
                  isLoading: _isLoading,
                  text: s.tr('Continue Now', 'Lanjutkan Sekarang'),
                  icon: Icons.arrow_forward_rounded,
                  height: 52,
                ),

                const SizedBox(height: 28),
              ],
                ),
              )),
            ),
          )),
        ),
      ),
    );
  }
}

class _RoleChoiceTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool isSelected;
  final AppThemeTokens tokens;
  final VoidCallback onTap;

  const _RoleChoiceTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.isSelected,
    required this.tokens,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: isSelected ? tokens.accentSecondary.withAlpha(50) : tokens.surface,
          borderRadius: BorderRadius.circular(tokens.cardRadius),
          border: Border.all(
            color: isSelected ? tokens.accent : tokens.border,
            width: isSelected ? tokens.borderWidth + 0.8 : tokens.borderWidth,
          ),
          boxShadow: (isSelected && tokens.hardShadow)
              ? [
                  BoxShadow(
                    color: tokens.border,
                    offset: const Offset(3.5, 3.5),
                    blurRadius: 0,
                  )
                ]
              : null,
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isSelected ? tokens.accent : tokens.surfaceAlt,
                shape: BoxShape.circle,
                border: Border.all(color: tokens.border, width: tokens.borderWidth),
              ),
              child: Icon(
                icon,
                color: isSelected ? AppTheme.onColor(tokens.accent) : tokens.textPrimary,
                size: 26,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontFamily: tokens.displayFamily,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: tokens.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontFamily: AppTheme.bodyFontFamily,
                      fontSize: 12,
                      color: tokens.textSecondary,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSelected ? tokens.accent : tokens.border.withAlpha(100),
                  width: tokens.borderWidth,
                ),
                color: isSelected ? tokens.accent : Colors.transparent,
              ),
              child: isSelected
                  ? Icon(
                      Icons.check,
                      size: 14,
                      color: AppTheme.onColor(tokens.accent),
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}
