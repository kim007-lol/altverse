// author_guide_screen.dart
import 'package:flutter/material.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/utils/money_rules.dart';

class AuthorGuideScreen extends StatelessWidget {
  const AuthorGuideScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = context.strings;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(title: Text(s.authorGuideTitle), backgroundColor: theme.scaffoldBackgroundColor, elevation: 0),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [theme.primaryColor, theme.primaryColor.withAlpha(178)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white.withAlpha(51),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.school_outlined, color: Colors.white, size: 28),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          s.authorGuideTitle,
                          style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    s.tr(
                      'Learn about the tier system, benefits, and how to maximize your potential as an author on AltVerse',
                      'Pelajari sistem tier, benefit, dan cara memaksimalkan potensi Anda sebagai author di AltVerse',
                    ),
                    style: const TextStyle(color: Colors.white70, fontSize: 14, height: 1.5),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Quick Navigation
            _buildSectionTitle(
              s.tr('Quick Navigation', 'Navigasi Cepat'),
              Icons.explore_outlined,
              theme.primaryColor,
            ),
            const SizedBox(height: 12),
            _buildQuickNavCard(
              context,
              s.tr('Tier System', 'Sistem Tier'),
              s.tr(
                'Learn about the 4 tier levels and how to level up',
                'Pelajari 4 level tier dan cara naik tier',
              ),
              Icons.military_tech_outlined,
              Colors.amber,
              () => _scrollToSection(context, _tierSystemKey),
            ),
            _buildQuickNavCard(
              context,
              s.tr('Benefits by Tier', 'Benefit per Tier'),
              s.tr(
                'See exclusive features for each tier',
                'Lihat fitur eksklusif setiap tier',
              ),
              Icons.card_giftcard_outlined,
              Colors.purple,
              () => _scrollToSection(context, _benefitsKey),
            ),
            _buildQuickNavCard(
              context,
              s.tr('How to Level Up', 'Cara Naik Tier'),
              s.tr(
                'Tips and strategies to upgrade your tier',
                'Tips dan strategi untuk upgrade tier',
              ),
              Icons.trending_up_outlined,
              Colors.green,
              () => _scrollToSection(context, _tipsKey),
            ),
            _buildQuickNavCard(
              context,
              s.tr('Monetization', 'Monetisasi'),
              s.tr(
                'How to earn money from your stories',
                'Cara menghasilkan uang dari karya Anda',
              ),
              Icons.monetization_on_outlined,
              Colors.orange,
              () => _scrollToSection(context, _monetizationKey),
            ),
            const SizedBox(height: 32),

            // Tier System Section
            _buildSectionTitle(
              s.tr('Author Tier System', 'Sistem Tier Author'),
              Icons.military_tech_outlined,
              Colors.amber,
              key: _tierSystemKey,
            ),
            const SizedBox(height: 12),
            _buildInfoCard(
              theme,
              s.tr('What is the Tier System?', 'Apa itu Tier System?'),
              s.tr(
                'The tier system is a recognition program that rewards authors with special benefits based on performance and achievements. The more active and successful you are, the higher your tier!',
                'Sistem tier adalah sistem penghargaan yang memberikan pengakuan dan benefit khusus kepada author berdasarkan performa dan pencapaian mereka. Semakin aktif dan sukses, semakin tinggi tier Anda!',
              ),
              Icons.info_outline,
              Colors.blue,
            ),
            const SizedBox(height: 16),

            // Tier Cards
            _buildTierCard(
              theme,
              s,
              'Bronze',
              Icons.local_fire_department_outlined,
              s.tr('Starter Tier', 'Tier Awal'),
              const Color(0xFFCD7F32),
              [
                s.tr(
                  'Default tier for all new authors',
                  'Tier default untuk semua author baru',
                ),
                s.tr(
                  'Basic access to create and publish series',
                  'Akses dasar untuk membuat dan publish series',
                ),
                s.tr('No special requirements', 'Tidak ada requirement khusus'),
              ],
              [],
            ),
            _buildTierCard(
              theme,
              s,
              'Silver',
              Icons.bolt_outlined,
              s.tr('Intermediate Tier', 'Tier Menengah'),
              const Color(0xFFC0C0C0),
              [
                s.tr('100+ Followers', '100+ Pengikut'),
                s.tr('100+ Total Views', '100+ Total Tayangan'),
              ],
              [
                (
                  Icons.palette_rounded,
                  Colors.pink,
                  s.tr('Banner Customization', 'Banner Kustom'),
                ),
                (
                  Icons.brush_rounded,
                  Colors.purple,
                  s.tr(
                    'Customize your profile banner',
                    'Bisa customize banner profile',
                  ),
                ),
              ],
            ),
            _buildTierCard(
              theme,
              s,
              'Gold',
              Icons.auto_awesome,
              s.tr('High Tier', 'Tier Tinggi'),
              const Color(0xFFFFD700),
              [
                s.tr('500+ Followers', '500+ Pengikut'),
                s.tr('1,000+ Total Views', '1.000+ Total Tayangan'),
              ],
              [
                (
                  Icons.palette_rounded,
                  Colors.pink,
                  s.tr('Banner Customization', 'Banner Kustom'),
                ),
                (
                  Icons.paid_rounded,
                  Colors.orange,
                  s.tr('Tipping Enabled', 'Tipping Aktif'),
                ),
                (
                  Icons.volunteer_activism_rounded,
                  Colors.deepOrange,
                  s.tr(
                    'Readers can send tips directly',
                    'Reader bisa mengirim tip langsung',
                  ),
                ),
              ],
            ),
            _buildTierCard(
              theme,
              s,
              'Diamond',
              Icons.diamond_outlined,
              s.tr('Very High Tier', 'Tier Sangat Tinggi'),
              const Color(0xFFB9F2FF),
              [
                s.tr('2,000+ Followers', '2.000+ Pengikut'),
                s.tr('5,000+ Total Views', '5.000+ Total Tayangan'),
              ],
              [
                (
                  Icons.palette_rounded,
                  Colors.pink,
                  s.tr('Banner Customization', 'Banner Kustom'),
                ),
                (
                  Icons.paid_rounded,
                  Colors.orange,
                  s.tr('Tipping Enabled', 'Tipping Aktif'),
                ),
                (
                  Icons.volunteer_activism_rounded,
                  Colors.deepOrange,
                  s.tr(
                    'Readers can send tips directly',
                    'Reader bisa mengirim tip langsung',
                  ),
                ),
                (
                  Icons.diamond_rounded,
                  Colors.cyan,
                  s.tr('Exclusive Diamond Border', 'Bingkai Diamond Eksklusif'),
                ),
                (
                  Icons.border_style_rounded,
                  Colors.blue,
                  s.tr(
                    'Blue crystal border on your profile',
                    'Border kristal biru di profil Anda',
                  ),
                ),
              ],
            ),
            _buildTierCard(
              theme,
              s,
              'Popular',
              Icons.verified,
              s.tr('Top Tier', 'Tier Tertinggi'),
              Colors.blue[500]!,
              [
                s.tr('7,000+ Followers', '7.000+ Pengikut'),
                s.tr('10,000+ Total Views', '10.000+ Total Tayangan'),
              ],
              [
                (
                  Icons.palette_rounded,
                  Colors.pink,
                  s.tr('Banner Customization', 'Banner Kustom'),
                ),
                (
                  Icons.paid_rounded,
                  Colors.orange,
                  s.tr('Tipping Enabled', 'Tipping Aktif'),
                ),
                (
                  Icons.verified_rounded,
                  Colors.blue,
                  s.tr('Verified Badge', 'Lencana Terverifikasi'),
                ),
                (
                  Icons.workspace_premium_rounded,
                  Colors.indigo,
                  s.tr('Official verification badge', 'Badge verifikasi resmi'),
                ),
                (
                  Icons.star_rounded,
                  Colors.amber,
                  s.tr(
                    'Priority Placement (coming soon)',
                    'Penempatan Prioritas (segera hadir)',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 32),

            // Benefits Section
            _buildSectionTitle(
              s.tr('Benefit Details', 'Benefit Detail'),
              Icons.card_giftcard_outlined,
              Colors.purple,
              key: _benefitsKey,
            ),
            const SizedBox(height: 12),

            _buildBenefitDetailCard(
              theme,
              Icons.palette_rounded,
              s.tr('Banner Customization', 'Banner Kustom'),
              'Silver+ / Author Pro',
              s.tr(
                'Upload a custom backdrop banner on your creator profile (unlocked at Silver Tier or with Author Pro) for personal branding and a richer visual header.',
                'Upload gambar banner latar di profil kreator Anda (terbuka mulai Tier Silver atau dengan Author Pro) untuk branding personal dan tampilan header yang lebih rapi.',
              ),
              Colors.pink,
            ),
            _buildBenefitDetailCard(
              theme,
              Icons.paid_rounded,
              s.tr('Tipping System', 'Sistem Tipping'),
              'Gold+',
              s.tr(
                'Readers can send coin tips directly to you as appreciation. Tips go straight to your wallet and can be withdrawn anytime.',
                'Reader bisa mengirim tip (koin) langsung ke Anda sebagai bentuk apresiasi. Tip masuk langsung ke wallet dan bisa ditarik kapan saja.',
              ),
              Colors.orange,
            ),
            _buildBenefitDetailCard(
              theme,
              Icons.verified_rounded,
              s.tr('Verified Badge', 'Lencana Terverifikasi'),
              'Popular',
              s.tr(
                'An official verification badge showing that you are a trusted and popular author. Boosts credibility and reader trust.',
                'Badge verifikasi resmi yang menunjukkan Anda adalah author terpercaya dan populer. Meningkatkan kredibilitas dan trust dari reader.',
              ),
              Colors.blue,
            ),
            const SizedBox(height: 32),

            // Tips Section
            _buildSectionTitle(
              s.tr('How to Level Up', 'Cara Naik Tier'),
              Icons.trending_up_outlined,
              Colors.green,
              key: _tipsKey,
            ),
            const SizedBox(height: 12),

            _buildTipsCard(theme, 'Bronze → Silver', [
              s.tr(
                'Focus on publishing quality episodes',
                'Fokus publish episode berkualitas',
              ),
              s.tr(
                'Promote your series on social media',
                'Promosikan series di social media',
              ),
              s.tr(
                'Engage with readers through comments',
                'Engage dengan reader melalui comments',
              ),
              s.tr(
                'Target: 100 followers & 100 views',
                'Target: 100 followers & 100 views',
              ),
            ], Colors.teal),
            _buildTipsCard(theme, 'Silver → Gold', [
              s.tr(
                'Publish new episodes consistently',
                'Konsisten publish episode baru',
              ),
              s.tr('Build a loyal fanbase', 'Build loyal fanbase'),
              s.tr(
                'Focus on quality content for organic views',
                'Fokus pada quality content untuk views organik',
              ),
              s.tr(
                'Target: 500 followers & 1,000 views',
                'Target: 500 followers & 1.000 views',
              ),
            ], Colors.amber),
            _buildTipsCard(theme, 'Gold → Diamond', [
              s.tr('Maintain strong view counts', 'Pertahankan views yang tinggi'),
              s.tr(
                'Increase interaction with your readers',
                'Tingkatkan interaksi dengan pembaca',
              ),
              s.tr('Focus on quality content', 'Fokus pada quality content'),
              s.tr(
                'Target: 2,000 followers & 5,000 views',
                'Target: 2.000 followers & 5.000 views',
              ),
            ], Colors.cyan),
            _buildTipsCard(theme, 'Diamond → Popular', [
              s.tr(
                'Maintain consistency in publishing',
                'Maintain consistency dalam publishing',
              ),
              s.tr(
                'Promote your work widely',
                'Promosikan karya Anda secara masif',
              ),
              s.tr(
                'Grow your fanbase & leverage tipping',
                'Grow fanbase & leverage tipping feature',
              ),
              s.tr(
                'Target: 7,000 followers & 100,000 views',
                'Target: 7.000 followers & 100.000 views',
              ),
            ], Colors.purple),
            const SizedBox(height: 32),

            // Monetization Section
            _buildSectionTitle(
              s.tr('Monetization System', 'Sistem Monetisasi'),
              Icons.monetization_on_outlined,
              Colors.orange,
              key: _monetizationKey,
            ),
            const SizedBox(height: 12),

            _buildMonetizationCard(
              theme,
              s.tr('Premium Episodes', 'Episode Premium'),
              s.tr('All Tiers', 'Semua Tier'),
              s.tr(
                'Set episodes as premium so readers unlock them with coins. You earn 80% of the unlock price.',
                'Set episode sebagai premium dan reader harus unlock dengan koin. Anda mendapat 80% dari harga unlock.',
              ),
              Icons.lock_outline,
              Colors.blue,
            ),
            _buildMonetizationCard(
              theme,
              s.tr('Tipping', 'Tipping'),
              'Gold+',
              s.tr(
                'Readers can send tips directly to you. 100% of tips go to your wallet with no deductions.',
                'Reader bisa mengirim tip langsung ke Anda. 100% tip masuk ke wallet Anda tanpa potongan.',
              ),
              Icons.volunteer_activism_outlined,
              Colors.pink,
            ),
            _buildMonetizationCard(
              theme,
              s.tr('Withdrawal', 'Penarikan Dana'),
              s.tr('All Tiers', 'Semua Tier'),
              s.tr(
                'Withdraw funds from your wallet to your bank account. Minimum withdrawal is ${MoneyRules.current.minWithdrawalCoins} coins (≈ Rp ${s.formatNumber(MoneyRules.toRupiah(MoneyRules.current.minWithdrawalCoins))}), based on platform settings.',
                'Tarik dana dari wallet ke rekening bank. Minimum penarikan ${MoneyRules.current.minWithdrawalCoins} coin (≈ Rp ${s.formatNumber(MoneyRules.toRupiah(MoneyRules.current.minWithdrawalCoins))}), mengikuti pengaturan platform.',
              ),
              Icons.account_balance_wallet_outlined,
              Colors.green,
            ),
            const SizedBox(height: 32),

            // FAQ Section
            _buildSectionTitle(
              s.tr('Frequently Asked Questions', 'Pertanyaan yang Sering Diajukan'),
              Icons.help_outline,
              Colors.indigo,
            ),
            const SizedBox(height: 12),

            _buildFAQCard(
              theme,
              s.tr(
                'How long does it take to level up?',
                'Berapa lama waktu untuk naik tier?',
              ),
              s.tr(
                'Tiers are calculated automatically by the system. Once you meet all requirements, your tier upgrades automatically within minutes.',
                'Tier dihitung otomatis oleh sistem. Begitu Anda memenuhi semua requirement, tier akan naik secara otomatis dalam beberapa menit.',
              ),
            ),
            _buildFAQCard(
              theme,
              s.tr('Can my tier drop?', 'Apakah tier bisa turun?'),
              s.tr(
                'No, your tier will never drop. Once you reach a tier, its benefits remain active even if your stats fluctuate.',
                'Tidak, tier tidak akan turun. Sekali Anda mencapai tier tertentu, benefit akan tetap aktif meskipun statistik turun.',
              ),
            ),
            _buildFAQCard(
              theme,
              s.tr(
                'How do I check my tier progress?',
                'Bagaimana cara melihat progress tier?',
              ),
              s.tr(
                'Open the Analytics screen to see your current tier and detailed progress toward the next tier.',
                'Buka Analytics screen, di sana Anda bisa melihat tier saat ini dan progress menuju tier berikutnya dengan detail.',
              ),
            ),
            _buildFAQCard(
              theme,
              s.tr(
                'Is there a fee to level up?',
                'Apakah ada biaya untuk naik tier?',
              ),
              s.tr(
                'No fee at all! The tier system is completely free and based solely on your performance.',
                'Tidak ada biaya sama sekali! Tier system sepenuhnya gratis dan berdasarkan performa Anda.',
              ),
            ),
            const SizedBox(height: 32),

            // Call to Action
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [Colors.green.shade600, Colors.green.shade400],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  const Icon(Icons.rocket_launch_outlined, color: Colors.white, size: 48),
                  const SizedBox(height: 12),
                  Text(
                    s.tr('Ready to Get Started?', 'Siap Memulai?'),
                    style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    s.tr(
                      'Start publishing quality episodes and build your fanbase. Higher tiers await!',
                      'Mulai publish episode berkualitas dan bangun fanbase Anda. Tier yang lebih tinggi menanti!',
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white70, fontSize: 14, height: 1.5),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.green.shade700,
                      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text(
                      s.tr('Back to Dashboard', 'Kembali ke Dashboard'),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  // Section keys for scrolling
  static final GlobalKey _tierSystemKey = GlobalKey();
  static final GlobalKey _benefitsKey = GlobalKey();
  static final GlobalKey _tipsKey = GlobalKey();
  static final GlobalKey _monetizationKey = GlobalKey();

  void _scrollToSection(BuildContext context, GlobalKey key) {
    Scrollable.ensureVisible(key.currentContext!, duration: const Duration(milliseconds: 500), curve: Curves.easeInOut);
  }

  Widget _buildSectionTitle(String title, IconData icon, Color color, {Key? key}) {
    return Row(
      key: key,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: color.withAlpha(38), borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, size: 20, color: color),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
      ],
    );
  }

  Widget _buildQuickNavCard(
    BuildContext context,
    String title,
    String subtitle,
    IconData icon,
    Color color,
    VoidCallback onTap,
  ) {
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: theme.cardColor,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withAlpha(76)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: color.withAlpha(38), borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, color: color, size: 24),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: TextStyle(fontSize: 12, color: Colors.grey[600])),
                ],
              ),
            ),
            Icon(Icons.arrow_forward_ios, size: 16, color: Colors.grey[400]),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoCard(ThemeData theme, String title, String description, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withAlpha(25),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withAlpha(76)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: color),
                ),
                const SizedBox(height: 6),
                Text(description, style: TextStyle(fontSize: 13, color: Colors.grey[700], height: 1.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTierCard(
    ThemeData theme,
    AppStrings s,
    String tierName,
    IconData tierIcon,
    String tierLevel,
    Color color,
    List<String> requirements,
    List<(IconData, Color, String)> benefits,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withAlpha(150), width: 2),
        boxShadow: [BoxShadow(color: color.withAlpha(40), blurRadius: 12, spreadRadius: 2, offset: const Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Icon(tierIcon, color: color, size: 28),
              Text(
                tierName,
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: color),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: color.withAlpha(38), borderRadius: BorderRadius.circular(8)),
                child: Text(
                  tierLevel,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: color),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Requirements
          Text(
            s.tr('Requirements:', 'Persyaratan:'),
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.grey[700]),
          ),
          const SizedBox(height: 6),
          ...requirements.map(
            (req) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Icon(Icons.check_circle_outline, size: 16, color: color),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(req, style: TextStyle(fontSize: 13, color: Colors.grey[700])),
                  ),
                ],
              ),
            ),
          ),

          // Benefits
          if (benefits.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              s.tr('Benefits:', 'Keuntungan:'),
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.grey[700]),
            ),
            const SizedBox(height: 6),
            ...benefits.map(
              (benefit) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: [
                    Icon(benefit.$1, size: 16, color: benefit.$2),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(benefit.$3, style: TextStyle(fontSize: 13, color: Colors.grey[700])),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBenefitDetailCard(
    ThemeData theme,
    IconData icon,
    String title,
    String tierRequired,
    String description,
    Color color,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.withAlpha(51)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Icon(icon, size: 20, color: color),
              Text(
                title,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: color.withAlpha(38), borderRadius: BorderRadius.circular(6)),
                child: Text(
                  tierRequired,
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: color),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(description, style: TextStyle(fontSize: 13, color: Colors.grey[700], height: 1.5)),
        ],
      ),
    );
  }

  Widget _buildTipsCard(ThemeData theme, String title, List<String> tips, Color color) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withAlpha(76)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color),
          ),
          const SizedBox(height: 10),
          ...tips.asMap().entries.map(
            (entry) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    margin: const EdgeInsets.only(top: 2),
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(color: color.withAlpha(38), shape: BoxShape.circle),
                    child: Text(
                      '${entry.key + 1}',
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: color),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(entry.value, style: TextStyle(fontSize: 13, color: Colors.grey[700], height: 1.4)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMonetizationCard(
    ThemeData theme,
    String title,
    String availability,
    String description,
    IconData icon,
    Color color,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.withAlpha(51)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: color.withAlpha(38), borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: color.withAlpha(38), borderRadius: BorderRadius.circular(6)),
                      child: Text(
                        availability,
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: color),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(description, style: TextStyle(fontSize: 13, color: Colors.grey[700], height: 1.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFAQCard(ThemeData theme, String question, String answer) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.withAlpha(51)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.help_outline, size: 20, color: Colors.indigo),
              const SizedBox(width: 10),
              Expanded(
                child: Text(question, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(left: 30),
            child: Text(answer, style: TextStyle(fontSize: 13, color: Colors.grey[700], height: 1.5)),
          ),
        ],
      ),
    );
  }
}
