import 'package:flutter/material.dart';
import '../../../core/l10n/app_strings.dart';

class RankingInfoScreen extends StatelessWidget {
  const RankingInfoScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = context.strings;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(s.rankingInfoTitle),
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: theme.textTheme.bodyLarge?.color,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ─── Intro ───
            Text(
              s.tr('How the ranking system works', 'Cara kerja sistem peringkat'),
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: theme.textTheme.bodyLarge?.color,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              s.tr(
                'Support your favorite creators and earn prestige. The more you interact, the higher your rank.',
                'Dukung kreator favoritmu dan raih prestise. Semakin aktif kamu berinteraksi, semakin tinggi peringkatmu.',
              ),
              style: TextStyle(
                fontSize: 13,
                color: Colors.grey[600],
                height: 1.5,
              ),
            ),
            const SizedBox(height: 24),

            // ─── Section 1: XP System ───
            _buildSection(
              theme,
              icon: Icons.trending_up_rounded,
              color: Colors.blue,
              title: s.tr('XP System', 'Sistem XP'),
              children: [
                _infoTile(s.tr('Comment on episodes', 'Komentar di episode'), '+2 XP'),
                _infoTile(s.tr('Unlock premium episode', 'Buka episode premium'), '+5 XP'),
                _infoTile(s.tr('Send tip/gift', 'Kirim tip/hadiah'), '+20 XP'),
                _infoTile(s.tr('Daily login', 'Login harian'), '+1 XP'),
                _infoTile(s.tr('Read 5 episodes', 'Baca 5 episode'), '+3 XP'),
                const SizedBox(height: 12),
                _descText(
                  s.tr(
                    'Your level is based on total lifetime XP. Higher level = comment priority boost.',
                    'Level kamu dihitung dari total XP seumur hidup. Semakin tinggi level, semakin tinggi prioritas komentarmu.',
                  ),
                ),
                const SizedBox(height: 8),
                _formulaBox(
                  s.tr('Level Formula', 'Rumus Level'),
                  s.tr(
                    'XP needed = 100 x current level\nLevel 1 -> 100 XP\nLevel 5 -> 500 XP\nLevel 10 -> 1,000 XP',
                    'XP dibutuhkan = 100 x level saat ini\nLevel 1 -> 100 XP\nLevel 5 -> 500 XP\nLevel 10 -> 1.000 XP',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // ─── Section 2: Supporter Tiers ───
            _buildSection(
              theme,
              icon: Icons.shield_rounded,
              color: Colors.amber[700]!,
              title: s.tr('Supporter Tiers (Permanent)', 'Tier Supporter (Permanen)'),
              children: [
                _tierRow('Supporter', s.tr('10+ coins', '10+ koin'), Colors.grey),
                _tierRow('Bronze', s.tr('100+ coins', '100+ koin'), const Color(0xFFCD7F32)),
                _tierRow('Silver', s.tr('500+ coins', '500+ koin'), const Color(0xFFC0C0C0)),
                _tierRow('Gold', s.tr('2,000+ coins', '2.000+ koin'), const Color(0xFFFFD700)),
                _tierRow('Diamond', s.tr('5,000+ coins', '5.000+ koin'), const Color(0xFF00E5FF)),
                const SizedBox(height: 12),
                _descText(
                  s.tr(
                    'Supporter badges are permanent and based on your total lifetime spending. They never reset.',
                    'Badge supporter bersifat permanen dan dihitung dari total dukungan seumur hidupmu. Tidak pernah direset.',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // ─── Section 3: Season System ───
            _buildSection(
              theme,
              icon: Icons.emoji_events_rounded,
              color: theme.primaryColor,
              title: s.tr('Season System (90 Days)', 'Sistem Musim (90 Hari)'),
              children: [
                _descText(
                  s.tr(
                    'Every 90 days, seasonal rankings reset and a new season begins. '
                    'Earn season XP through all activities. Only the Top 1-5 receive exclusive rewards.',
                    'Setiap 90 hari, peringkat musim direset dan musim baru dimulai. '
                    'Kumpulkan XP musim dari semua aktivitas. Hanya peringkat 1-5 yang mendapat hadiah eksklusif.',
                  ),
                ),
                const SizedBox(height: 12),
                _rewardRow(
                  '#1',
                  s.tr(
                    '100 coins + Exclusive Frame + 7-day Early Access',
                    '100 koin + Bingkai Eksklusif + Akses Awal 7 hari',
                  ),
                ),
                _rewardRow(
                  '#2',
                  s.tr(
                    '75 coins + Premium Frame + 5-day Early Access',
                    '75 koin + Bingkai Premium + Akses Awal 5 hari',
                  ),
                ),
                _rewardRow(
                  '#3',
                  s.tr(
                    '50 coins + Premium Frame + 3-day Early Access',
                    '50 koin + Bingkai Premium + Akses Awal 3 hari',
                  ),
                ),
                _rewardRow('#4-5', s.tr('25 coins + Season Badge', '25 koin + Badge Musim')),
                const SizedBox(height: 12),
                _descText(
                  s.tr(
                    'Per-Creator rankings also exist. Support a specific creator to rank higher on their supporter leaderboard.',
                    'Tersedia juga peringkat per kreator. Dukung kreator tertentu agar peringkatmu naik di leaderboard supporter mereka.',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // ─── Section 4: Comment Priority ───
            _buildSection(
              theme,
              icon: Icons.forum_rounded,
              color: Colors.teal,
              title: s.tr('Comment Priority System', 'Sistem Prioritas Komentar'),
              children: [
                _descText(
                  s.tr(
                    'Comments are sorted by a priority score so that the most engaged readers\' comments appear first.',
                    'Komentar diurutkan berdasarkan skor prioritas agar komentar dari pembaca paling aktif tampil lebih dulu.',
                  ),
                ),
                const SizedBox(height: 12),
                _formulaBox(
                  s.tr('Priority Score Formula', 'Rumus Skor Prioritas'),
                  s.tr(
                    'Score = (likes x 2)\n'
                        '      + (reader level x 1.5)\n'
                        '      + (supporter weight)\n'
                        '      + (season rank bonus)',
                    'Skor = (suka x 2)\n'
                        '     + (level pembaca x 1,5)\n'
                        '     + (bobot supporter)\n'
                        '     + (bonus peringkat musim)',
                  ),
                ),
                const SizedBox(height: 12),
                _descText(
                  s.tr(
                    'This means quality and consistency matter more than spending alone.',
                    'Artinya kualitas dan konsistensi lebih berpengaruh daripada pengeluaran semata.',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // ─── Section 5: Fair Play ───
            _buildSection(
              theme,
              icon: Icons.verified_user_rounded,
              color: Colors.green,
              title: s.tr('Fair Play', 'Bermain Adil'),
              children: [
                _bulletItem(s.tr('Anti-spam detection on comments', 'Deteksi anti-spam pada komentar')),
                _bulletItem(s.tr('Donation fraud protection', 'Perlindungan dari penipuan donasi')),
                _bulletItem(s.tr('No XP farming allowed', 'Dilarang melakukan farming XP')),
                _bulletItem(s.tr('Season rewards only for Top 1-5', 'Hadiah musim hanya untuk Top 1-5')),
                const SizedBox(height: 12),
                _descText(
                  s.tr(
                    'We keep the economy healthy and competition fair. Only genuine engagement is rewarded.',
                    'Kami menjaga ekonomi tetap sehat dan kompetisi tetap adil. Hanya interaksi asli yang mendapat hadiah.',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ─── Section Builder ───
  static Widget _buildSection(
    ThemeData theme, {
    required IconData icon,
    required Color color,
    required String title,
    required List<Widget> children,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.withAlpha(25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: color.withAlpha(20),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 18, color: color),
              ),
              const SizedBox(width: 10),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }

  // ─── Helpers ───
  static Widget _infoTile(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontSize: 13, color: Colors.grey[700])),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.blue.withAlpha(15),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Colors.blue,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static Widget _tierRow(String name, String requirement, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              name,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: color == Colors.grey ? Colors.grey[600] : color,
              ),
            ),
          ),
          Text(
            requirement,
            style: TextStyle(fontSize: 12, color: Colors.grey[500]),
          ),
        ],
      ),
    );
  }

  static Widget _rewardRow(String rank, String reward) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 40,
            child: Text(
              rank,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: Colors.amber[800],
              ),
            ),
          ),
          Expanded(
            child: Text(
              reward,
              style: TextStyle(fontSize: 12, color: Colors.grey[600]),
            ),
          ),
        ],
      ),
    );
  }

  static Widget _formulaBox(String title, String formula) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey[50],
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.withAlpha(30)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: Colors.grey[500],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            formula,
            style: TextStyle(
              fontSize: 12,
              fontFamily: 'monospace',
              color: Colors.grey[800],
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  static Widget _bulletItem(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 6),
            width: 5,
            height: 5,
            decoration: BoxDecoration(
              color: Colors.green,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 13, color: Colors.grey[700]),
            ),
          ),
        ],
      ),
    );
  }

  static Widget _descText(String text) {
    return Text(
      text,
      style: TextStyle(fontSize: 13, color: Colors.grey[600], height: 1.5),
    );
  }
}
