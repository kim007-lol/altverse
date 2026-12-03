// reader_guide_screen.dart
import 'package:flutter/material.dart';
import '../../../core/l10n/app_strings.dart';

class ReaderGuideScreen extends StatelessWidget {
  const ReaderGuideScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = context.strings;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(title: Text(s.readerGuideTitle), backgroundColor: theme.scaffoldBackgroundColor, elevation: 0),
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
                  colors: [theme.primaryColor, theme.primaryColor.withValues(alpha: 0.7)],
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
                          color: Colors.white.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.school_outlined, color: Colors.white, size: 28),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          s.readerGuideTitle,
                          style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    s.tr(
                      'Learn how to earn XP, level up, collect badges, and compete on the leaderboard!',
                      'Pelajari cara mendapat XP, naik level, mengumpulkan badges, dan bersaing di leaderboard!',
                    ),
                    style: const TextStyle(color: Colors.white70, fontSize: 14, height: 1.5),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Quick Navigation
            _buildSectionTitle(s.tr('Quick Navigation', 'Navigasi Cepat'), Icons.explore_outlined, theme.primaryColor),
            const SizedBox(height: 12),
            _buildQuickNavCard(
              context,
              s.tr('XP & Leveling', 'XP & Level'),
              s.tr('How to earn XP and level up', 'Cara mendapat XP dan naik level'),
              Icons.bolt_rounded,
              Colors.orange,
              () => _scrollToSection(context, _xpSystemKey),
            ),
            _buildQuickNavCard(
              context,
              s.tr('Mission System', 'Sistem Misi'),
              s.tr('Daily, weekly, and lifetime missions', 'Misi harian, mingguan, dan seumur hidup'),
              Icons.flag_outlined,
              Colors.blue,
              () => _scrollToSection(context, _missionKey),
            ),
            _buildQuickNavCard(
              context,
              s.badgeCollectionTitle,
              s.tr('30+ badges to collect', '30+ badge untuk dikumpulkan'),
              Icons.military_tech_outlined,
              Colors.purple,
              () => _scrollToSection(context, _badgeKey),
            ),
            _buildQuickNavCard(
              context,
              s.leaderboardTitle,
              s.tr('Compete and win rewards', 'Bersaing dan menangkan hadiah'),
              Icons.emoji_events_outlined,
              Colors.amber,
              () => _scrollToSection(context, _leaderboardKey),
            ),
            _buildQuickNavCard(
              context,
              s.tr('Supporter Level', 'Level Supporter'),
              s.tr('Permanent tiers based on lifetime spending', 'Tier permanen berdasarkan total dukungan'),
              Icons.workspace_premium_outlined,
              Colors.purple,
              () => _scrollToSection(context, _supporterKey),
            ),
            _buildQuickNavCard(
              context,
              s.tr('Season System', 'Sistem Musim'),
              s.tr('3-month competition with seasonal rewards', 'Kompetisi 3 bulan dengan hadiah musim'),
              Icons.calendar_today_outlined,
              Colors.indigo,
              () => _scrollToSection(context, _seasonKey),
            ),
            _buildQuickNavCard(
              context,
              s.tr('Coin Economy', 'Ekonomi Koin'),
              s.tr('Earning, spending, and top-up', 'Mendapatkan, menggunakan, dan top-up koin'),
              Icons.monetization_on_outlined,
              Colors.green,
              () => _scrollToSection(context, _coinKey),
            ),
            const SizedBox(height: 32),

            // XP System Section
            _buildSectionTitle(
              s.tr('XP & Leveling System', 'Sistem XP & Level'),
              Icons.bolt_rounded,
              Colors.orange,
              key: _xpSystemKey,
            ),
            const SizedBox(height: 12),
            _buildInfoCard(
              theme,
              s.tr('What is XP?', 'Apa itu XP?'),
              s.tr(
                'XP (Experience Points) are points you collect through various activities. The more XP you earn, the higher your level!',
                'XP (Experience Points) adalah poin yang kamu kumpulkan melalui berbagai aktivitas. Semakin banyak XP, semakin tinggi level kamu!',
              ),
              Icons.info_outline,
              Colors.blue,
            ),
            const SizedBox(height: 16),

            // XP Activities
            _buildXpActivityCard(
              theme,
              Icons.chat_bubble_outline_rounded,
              s.tr('Comment', 'Komentar'),
              '5 XP',
              s.tr('Max 50 XP/day (10 comments)', 'Maks 50 XP/hari (10 komentar)'),
              Colors.blue,
            ),
            _buildXpActivityCard(
              theme,
              Icons.favorite_border_rounded,
              s.tr('Like Received', 'Suka Diterima'),
              '2 XP',
              s.tr('Max 40 XP/day (20 likes)', 'Maks 40 XP/hari (20 suka)'),
              Colors.pink,
            ),
            _buildXpActivityCard(
              theme,
              Icons.door_front_door_outlined,
              s.tr('Daily Login', 'Login Harian'),
              '5 XP',
              s.tr('Once per day', 'Sekali per hari'),
              Colors.green,
            ),
            _buildXpActivityCard(
              theme,
              Icons.menu_book_rounded,
              s.tr('Read Episode', 'Baca Episode'),
              '3 XP',
              s.tr('Max 30 XP/day (10 episodes)', 'Maks 30 XP/hari (10 episode)'),
              Colors.purple,
            ),

            const SizedBox(height: 16),
            _buildInfoCard(
              theme,
              s.tr('Level System', 'Sistem Level'),
              s.tr(
                'Levels are calculated from total XP. Level 1 = 100 XP, Level 10 = 10,000 XP, Level 100 = 1,000,000 XP. Every level up grants a reward!',
                'Level dihitung dari total XP. Level 1 = 100 XP, Level 10 = 10.000 XP, Level 100 = 1.000.000 XP. Setiap naik level dapat hadiah!',
              ),
              Icons.trending_up,
              Colors.green,
            ),
            const SizedBox(height: 32),

            // Mission System
            _buildSectionTitle(
              s.tr('Mission System', 'Sistem Misi'),
              Icons.flag_outlined,
              Colors.blue,
              key: _missionKey,
            ),
            const SizedBox(height: 12),

            _buildMissionTypeCard(
              theme,
              Icons.today_rounded,
              s.missionsDailyTab,
              s.tr('Resets daily at 00:00', 'Reset setiap hari 00:00'),
              [
                s.tr('Daily Login -> 10 XP', 'Login Harian -> 10 XP'),
                s.tr('Read 5 episodes -> 25 XP', 'Baca 5 episode -> 25 XP'),
                s.tr('Comment 3 times -> 20 XP', 'Komentar 3 kali -> 20 XP'),
                s.tr('Like 5 episodes -> 15 XP', 'Sukai 5 episode -> 15 XP'),
              ],
              s.tr('Total: 70 XP/day', 'Total: 70 XP/hari'),
              Colors.blue,
            ),
            _buildMissionTypeCard(
              theme,
              Icons.date_range_rounded,
              s.tr('Weekly Missions', 'Misi Mingguan'),
              s.tr('Resets every Monday at 00:00', 'Reset setiap Senin 00:00'),
              [
                s.tr('Read 25 episodes -> 150 XP', 'Baca 25 episode -> 150 XP'),
                s.tr('Comment 15 times -> 100 XP', 'Komentar 15 kali -> 100 XP'),
                s.tr('Follow 5 creators -> 50 XP', 'Ikuti 5 kreator -> 50 XP'),
                s.tr('Bookmark 5 series -> 50 XP', 'Simpan 5 series -> 50 XP'),
                s.tr('7-day login streak -> 200 XP', 'Login beruntun 7 hari -> 200 XP'),
              ],
              s.tr('Total: 550 XP/week', 'Total: 550 XP/minggu'),
              Colors.indigo,
            ),
            _buildMissionTypeCard(
              theme,
              Icons.emoji_events_rounded,
              s.tr('Lifetime Missions', 'Misi Seumur Hidup'),
              s.tr('One-time achievements', 'Pencapaian satu kali'),
              [
                s.tr('Read 100 episodes -> 500 XP + 50 coins', 'Baca 100 episode -> 500 XP + 50 koin'),
                s.tr('Read 500 episodes -> 1,000 XP + 250 coins', 'Baca 500 episode -> 1.000 XP + 250 koin'),
                s.tr('Read 1,000 episodes -> 3,000 XP + 1,000 coins', 'Baca 1.000 episode -> 3.000 XP + 1.000 koin'),
                s.tr('Comment 100 times -> 400 XP + 100 coins', 'Komentar 100 kali -> 400 XP + 100 koin'),
                s.tr('Follow 50 creators -> 300 XP + 100 coins', 'Ikuti 50 kreator -> 300 XP + 100 koin'),
                s.tr('Bookmark 50 series -> 300 XP + 100 coins', 'Simpan 50 series -> 300 XP + 100 koin'),
                s.tr('Spend 500 coins -> 500 XP + 200 coins', 'Belanjakan 500 koin -> 500 XP + 200 koin'),
              ],
              s.tr('Total: 6,000 XP + 1,800 coins', 'Total: 6.000 XP + 1.800 koin'),
              Colors.purple,
            ),
            const SizedBox(height: 32),

            // Badge System
            _buildSectionTitle(
              s.badgeCollectionTitle,
              Icons.military_tech_outlined,
              Colors.purple,
              key: _badgeKey,
            ),
            const SizedBox(height: 12),

            _buildBadgeCategoryCard(theme, Icons.menu_book_rounded, s.tr('Reader Badges', 'Badge Pembaca'), [
              s.tr('Bookworm (10 chapters)', 'Bookworm (10 chapter)'),
              s.tr('Avid Reader (50 chapters)', 'Avid Reader (50 chapter)'),
              s.tr('Scholar (100 chapters)', 'Scholar (100 chapter)'),
              s.tr('Completionist (finish 1 AU)', 'Completionist (selesaikan 1 AU)'),
              s.tr('Marathoner (finish 10 AUs)', 'Marathoner (selesaikan 10 AU)'),
              s.tr('Collector (first bookmark)', 'Collector (bookmark pertama)'),
            ], Colors.blue),
            _buildBadgeCategoryCard(theme, Icons.chat_bubble_outline_rounded, s.tr('Social Badges', 'Badge Sosial'), [
              s.tr('Vocal Reader (first comment)', 'Vocal Reader (komentar pertama)'),
              s.tr('Social Butterfly (follow 5 creators)', 'Social Butterfly (ikuti 5 kreator)'),
              s.tr('Networker (follow 20 creators)', 'Networker (ikuti 20 kreator)'),
              s.tr('Consistent (7-day streak)', 'Consistent (streak 7 hari)'),
            ], Colors.green),
            _buildBadgeCategoryCard(theme, Icons.diamond_outlined, s.tr('Supporter Badges', 'Badge Supporter'), [
              s.tr('Silver Supporter (500 coins)', 'Perak Supporter (500 koin)'),
              s.tr('Gold Supporter (1,000 coins)', 'Emas Supporter (1.000 koin)'),
              s.tr('Diamond Supporter (2,000 coins)', 'Diamond Supporter (2.000 koin)'),
              s.tr('Platinum Supporter (5,000 coins)', 'Platinum Supporter (5.000 koin)'),
              s.tr('Legendary Supporter (10,000 coins)', 'Legendary Supporter (10.000 koin)'),
            ], Colors.amber),
            _buildBadgeCategoryCard(theme, Icons.star_outline_rounded, s.tr('Creator Badges', 'Badge Kreator'), [
              s.tr('Debut Author (first AU)', 'Debut Author (AU pertama)'),
              s.tr('Rising Star (1,000 AU views)', 'Rising Star (AU 1.000 tayangan)'),
              s.tr('Trending Author (10K AU views)', 'Trending Author (AU 10K tayangan)'),
              s.tr('Influencer (100 followers)', 'Influencer (100 pengikut)'),
              s.tr('Storyteller (complete 1 AU)', 'Storyteller (selesaikan 1 AU)'),
            ], Colors.orange),
            const SizedBox(height: 32),

            // Leaderboard
            _buildSectionTitle(
              s.tr('Leaderboard & Ranking', 'Leaderboard & Peringkat'),
              Icons.emoji_events_outlined,
              Colors.amber,
              key: _leaderboardKey,
            ),
            const SizedBox(height: 12),

            _buildLeaderboardCard(
              theme,
              Icons.stars_rounded,
              s.tr('Global XP', 'XP Global'),
              s.tr('Ranked by total XP earned in the current season', 'Peringkat berdasarkan total XP dalam musim'),
              s.tr('Top 5 earn coins: #1: 50, #2: 40, #3: 30, #4: 20, #5: 10', 'Top 5 dapat koin: #1: 50, #2: 40, #3: 30, #4: 20, #5: 10'),
              Colors.orange,
            ),
            _buildLeaderboardCard(
              theme,
              Icons.monetization_on_outlined,
              s.tr('Top Supporters', 'Top Supporter'),
              s.tr('Ranked by coins spent during the season', 'Peringkat berdasarkan koin dipakai dalam musim'),
              s.tr('Top 3 receive recognition badges', 'Top 3 mendapat badge penghargaan'),
              Colors.green,
            ),
            _buildLeaderboardCard(
              theme,
              Icons.people_alt_outlined,
              s.leaderboardTopAuthors,
              s.tr('Ranked by coins earned during the season', 'Peringkat berdasarkan koin diperoleh dalam musim'),
              s.tr('Top 3 receive recognition badges', 'Top 3 mendapat badge penghargaan'),
              Colors.blue,
            ),

            const SizedBox(height: 16),
            _buildInfoCard(
              theme,
              s.tr('Season Rewards', 'Hadiah Musim'),
              s.tr(
                'Top 10 Global XP: #1: 100 coins + Apex Gold Nameplate, #2: 60 coins + Silver Sheen Nameplate, #3: 40 coins + Bronze Sheen Nameplate, #4-#10: 20 coins + Top 10 Slate Nameplate. Top Creators: 60/30/14 days Author Pro + Rare Badges. Top Supporters: Emperor & Royal Supporter Badges + Imperial Violet Nameplate.',
                'Top 10 Global XP: #1: 100 koin + Apex Gold Nameplate, #2: 60 koin + Silver Sheen Nameplate, #3: 40 koin + Bronze Sheen Nameplate, #4-#10: 20 koin + Top 10 Slate Nameplate. Top Author: 60/30/14 hari Author Pro + Badge Langka. Top Supporter: Emperor & Royal Supporter Badge + Imperial Violet Nameplate.',
              ),
              Icons.card_giftcard,
              Colors.amber,
            ),
            const SizedBox(height: 32),

            // Daily Reward
            _buildSectionTitle(
              s.tr('Daily Reward System', 'Sistem Hadiah Harian'),
              Icons.card_giftcard_outlined,
              Colors.green,
            ),
            const SizedBox(height: 12),

            _buildDailyRewardCard(
              theme,
              s.tr('Streak-Based Rewards', 'Hadiah Berbasis Streak'),
              [
                s.tr('Day 1: 10 XP', 'Hari 1: 10 XP'),
                s.tr('Day 2: 20 XP', 'Hari 2: 20 XP'),
                s.tr('Day 3: 30 XP', 'Hari 3: 30 XP'),
                s.tr('Day 4: 40 XP', 'Hari 4: 40 XP'),
                s.tr('Day 5: 50 XP', 'Hari 5: 50 XP'),
                s.tr('Day 10: 100 XP', 'Hari 10: 100 XP'),
                s.tr('Day 30: 300 XP', 'Hari 30: 300 XP'),
              ],
              s.tr(
                'Formula: Streak x 10 XP (unlimited growth). Maintain your streak by logging in every day!',
                'Rumus: Streak x 10 XP (pertumbuhan tanpa batas). Pertahankan streak dengan login setiap hari!',
              ),
              Colors.green,
            ),
            const SizedBox(height: 32),

            // Supporter Level System
            _buildSectionTitle(
              s.tr('Supporter Level System', 'Sistem Level Supporter'),
              Icons.workspace_premium_outlined,
              Colors.purple,
              key: _supporterKey,
            ),
            const SizedBox(height: 12),

            _buildInfoCard(
              theme,
              s.tr('What is Supporter Level?', 'Apa itu Level Supporter?'),
              s.tr(
                'Supporter Level is a permanent tier based on total lifetime coins spent. The more you support creators, the higher your level!',
                'Level Supporter adalah tier permanen berdasarkan total koin yang kamu belanjakan seumur hidup. Semakin banyak dukunganmu, semakin tinggi levelmu!',
              ),
              Icons.info_outline,
              Colors.purple,
            ),
            const SizedBox(height: 16),

            _buildSupporterLevelCard(theme, Icons.eco_rounded, 'Supporter', s.tr('10+ coins', '10+ koin'), s.tr('Weight: 0', 'Bobot: 0'), Colors.grey),
            _buildSupporterLevelCard(theme, Icons.emoji_events_rounded, 'Bronze', s.tr('100+ coins', '100+ koin'), s.tr('Weight: 5', 'Bobot: 5'), const Color(0xFFCD7F32)),
            _buildSupporterLevelCard(theme, Icons.emoji_events_rounded, 'Silver', s.tr('500+ coins', '500+ koin'), s.tr('Weight: 10', 'Bobot: 10'), const Color(0xFFC0C0C0)),
            _buildSupporterLevelCard(theme, Icons.emoji_events_rounded, 'Gold', s.tr('2,000+ coins', '2.000+ koin'), s.tr('Weight: 20', 'Bobot: 20'), const Color(0xFFFFD700)),
            _buildSupporterLevelCard(theme, Icons.diamond_rounded, 'Diamond', s.tr('5,000+ coins', '5.000+ koin'), s.tr('Weight: 40', 'Bobot: 40'), const Color(0xFF00E5FF)),

            const SizedBox(height: 16),
            _buildInfoCard(
              theme,
              s.tr('Supporter Level Benefits', 'Manfaat Level Supporter'),
              s.tr(
                'Higher weight gives your comments a priority boost so they appear higher. Plus, you unlock exclusive profile badges!',
                'Bobot lebih tinggi meningkatkan prioritas komentarmu agar tampil lebih atas. Ditambah badge eksklusif di profilmu!',
              ),
              Icons.star_outline,
              Colors.amber,
            ),
            const SizedBox(height: 32),

            // Season System
            _buildSectionTitle(
              s.tr('Season System', 'Sistem Musim'),
              Icons.calendar_today_outlined,
              Colors.indigo,
              key: _seasonKey,
            ),
            const SizedBox(height: 12),

            _buildInfoCard(
              theme,
              s.tr('What is a Season?', 'Apa itu Musim?'),
              s.tr(
                'A season is a 3-month (90-day) competition period. Each season, leaderboards reset to 0 and seasonal rewards are awarded when the season ends.',
                'Musim adalah periode kompetisi 3 bulan (90 hari). Setiap musim, leaderboard direset dari 0 dan hadiah musim dibagikan saat musim berakhir.',
              ),
              Icons.info_outline,
              Colors.indigo,
            ),
            const SizedBox(height: 16),

            _buildSeasonInfoCard(
              theme,
              Icons.calendar_today_rounded,
              s.tr('Duration', 'Durasi'),
              s.tr('90 days (3 months)', '90 hari (3 bulan)'),
              s.tr('Seasons rotate automatically when they end', 'Musim otomatis berganti setelah berakhir'),
              Colors.blue,
            ),
            _buildSeasonInfoCard(
              theme,
              Icons.emoji_events_rounded,
              s.tr('Rewards', 'Hadiah'),
              s.tr('Top 5 XP: 10-50 coins', 'Top 5 XP: 10-50 koin'),
              s.tr('Top 3 Supporters & Creators: Recognition badges', 'Top 3 Supporter & Kreator: Badge penghargaan'),
              Colors.green,
            ),
            _buildSeasonInfoCard(
              theme,
              Icons.autorenew_rounded,
              s.tr('Rotation', 'Rotasi'),
              s.tr('Automatic', 'Otomatis'),
              s.tr('A new season starts right after the previous one ends', 'Musim baru dimulai tepat setelah musim sebelumnya berakhir'),
              Colors.orange,
            ),

            const SizedBox(height: 16),
            _buildInfoCard(
              theme,
              s.tr('Season Leaderboard', 'Leaderboard Musim'),
              s.tr(
                'XP, spending, and earnings are tracked per season, giving new readers a fair chance to compete!',
                'XP, pengeluaran, dan pendapatan dihitung per musim agar pembaca baru punya peluang adil untuk bersaing!',
              ),
              Icons.leaderboard,
              Colors.purple,
            ),
            const SizedBox(height: 32),

            // Coin Economy
            _buildSectionTitle(
              s.tr('Coin Economy', 'Ekonomi Koin'),
              Icons.monetization_on_outlined,
              Colors.green,
              key: _coinKey,
            ),
            const SizedBox(height: 12),

            _buildInfoCard(
              theme,
              s.tr('What are Coins?', 'Apa itu Koin?'),
              s.tr(
                'Coins are virtual currency used to support your favorite creators. Purchase coins via top-up and use them to unlock episodes or send tips!',
                'Koin adalah mata uang virtual untuk mendukung kreator favoritmu. Beli lewat top-up dan gunakan untuk membuka episode atau mengirim tip!',
              ),
              Icons.info_outline,
              Colors.green,
            ),
            const SizedBox(height: 16),

            // Earning Coins
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.green.withAlpha(15),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.green.withAlpha(50)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.add_circle_outline, color: Colors.green, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        s.tr('How to Get Coins', 'Cara Mendapat Koin'),
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.green),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _buildCoinMethodRow(
                    Icons.account_balance_wallet_outlined,
                    s.walletTopUpTab,
                    s.tr('Purchase coin packages (Rp 10K - 100K)', 'Beli paket koin (Rp 10K - 100K)'),
                    Colors.green,
                  ),
                  _buildCoinMethodRow(
                    Icons.gps_fixed_rounded,
                    s.tr('Complete Missions', 'Selesaikan Misi'),
                    s.tr('Lifetime missions grant coin rewards', 'Misi seumur hidup memberikan hadiah koin'),
                    Colors.green,
                  ),
                  _buildCoinMethodRow(
                    Icons.emoji_events_rounded,
                    s.tr('Season Rewards', 'Hadiah Musim'),
                    s.tr('Top 10 Global XP earn 20-100 coins per season', 'Top 10 Global XP mendapat 20-100 koin per musim'),
                    Colors.green,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Spending Coins
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.orange.withAlpha(15),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.orange.withAlpha(50)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.remove_circle_outline, color: Colors.orange, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        s.tr('How to Spend Coins', 'Cara Menggunakan Koin'),
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.orange),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _buildCoinMethodRow(
                    Icons.lock_open_rounded,
                    s.tr('Unlock Episodes', 'Buka Episode'),
                    s.tr('Read premium episodes (prices vary)', 'Baca episode premium (harga bervariasi)'),
                    Colors.orange,
                  ),
                  _buildCoinMethodRow(
                    Icons.volunteer_activism_outlined,
                    s.tr('Send Tips', 'Kirim Tip'),
                    s.tr('Support your favorite creators (min 10 coins)', 'Dukung kreator favoritmu (min 10 koin)'),
                    Colors.orange,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Top-Up Packages
            _buildInfoCard(
              theme,
              s.tr('Top-Up Packages', 'Paket Top-Up'),
              s.tr(
                'Basic: Rp 10K -> 100 coins\nStandard: Rp 25K -> 260 coins (+10 bonus)\nPremium: Rp 50K -> 550 coins (+50 bonus)\nWhale: Rp 100K -> 1,150 coins (+150 bonus)',
                'Basic: Rp 10K -> 100 koin\nStandard: Rp 25K -> 260 koin (+10 bonus)\nPremium: Rp 50K -> 550 koin (+50 bonus)\nWhale: Rp 100K -> 1.150 koin (+150 bonus)',
              ),
              Icons.shopping_cart_outlined,
              Colors.blue,
            ),
            const SizedBox(height: 32),

            // Tips Section
            _buildSectionTitle(
              s.tr('Tips to Maximize XP', 'Tips Maksimalkan XP'),
              Icons.lightbulb_outline,
              Colors.amber,
            ),
            const SizedBox(height: 12),

            _buildTipsCard(theme, s.tr('Daily Routine', 'Rutinitas Harian'), [
              s.tr('Log in every day to maintain your XP streak bonus', 'Login setiap hari untuk menjaga bonus streak XP'),
              s.tr('Claim daily reward (streak x 10 XP)', 'Klaim hadiah harian (streak x 10 XP)'),
              s.tr('Complete all daily missions (70 XP total)', 'Selesaikan semua misi harian (total 70 XP)'),
              s.tr('Read 10 episodes (30 XP cap)', 'Baca 10 episode (batas 30 XP)'),
              s.tr('Comment 10 times (50 XP cap)', 'Komentar 10 kali (batas 50 XP)'),
              s.tr('Engage with the community to receive likes', 'Berinteraksi dengan komunitas untuk menerima suka'),
            ], Colors.teal),
            _buildTipsCard(theme, s.tr('Weekly Goals', 'Target Mingguan'), [
              s.tr('Complete all daily missions every day (70 x 7 = 490 XP)', 'Selesaikan semua misi harian tiap hari (70 x 7 = 490 XP)'),
              s.tr('Complete all weekly missions (550 XP total)', 'Selesaikan semua misi mingguan (total 550 XP)'),
              s.tr('Maintain your login streak for bonus XP', 'Jaga streak login untuk bonus XP'),
              s.tr('Collect new badges from achievements', 'Kumpulkan badge baru dari pencapaian'),
              s.tr('Aim for the leaderboard top 100', 'Targetkan masuk top 100 leaderboard'),
            ], Colors.indigo),
            const SizedBox(height: 32),

            // FAQ
            _buildSectionTitle(s.tr('FAQ', 'Pertanyaan Umum (FAQ)'), Icons.help_outline, Colors.indigo),
            const SizedBox(height: 12),

            _buildFAQCard(
              theme,
              s.tr('What is the maximum XP per day?', 'Berapa maksimal XP per hari?'),
              s.tr(
                'Around 225+ XP/day: 125 XP from activities (with daily caps), 70 XP from daily missions, ~79 XP/day average from weekly missions, plus streak x 10 XP from daily rewards (unlimited).',
                'Sekitar 225+ XP/hari: 125 XP dari aktivitas (dengan batas harian), 70 XP dari misi harian, rata-rata 79 XP/hari dari misi mingguan, ditambah streak x 10 XP dari hadiah harian (tanpa batas).',
              ),
            ),
            _buildFAQCard(
              theme,
              s.tr('How can I level up faster?', 'Bagaimana cara naik level cepat?'),
              s.tr(
                'Complete all daily missions (70 XP), keep your daily check-in streak going (10+ XP), read and comment daily up to the 125 XP cap, and finish all weekly missions (550 XP total).',
                'Selesaikan semua misi harian (70 XP), pertahankan streak hadiah harian (10+ XP), baca dan komentar tiap hari hingga batas 125 XP, lalu selesaikan misi mingguan (total 550 XP).',
              ),
            ),
            _buildFAQCard(
              theme,
              s.tr('Can XP ever be lost?', 'Apakah XP bisa hilang?'),
              s.tr(
                'No! All earned XP is permanent and your level will never decrease.',
                'Tidak! XP yang sudah dikumpulkan bersifat permanen dan levelmu tidak akan turun.',
              ),
            ),
            _buildFAQCard(
              theme,
              s.tr('How do I reach the leaderboard Top 5?', 'Bagaimana cara masuk Top 5 leaderboard?'),
              s.tr(
                'Maximize your daily XP (225+ per day), never miss daily missions, maintain your check-in streak, and stay active for the full 3-month season.',
                'Maksimalkan XP harian (225+ per hari), jangan lewatkan misi harian, jaga streak check-in, dan aktif penuh sepanjang musim 3 bulan.',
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
                    s.tr('Ready to Begin?', 'Siap Memulai?'),
                    style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    s.tr(
                      'Start reading, complete missions, and collect badges! Level up and compete on the leaderboard!',
                      'Mulai baca, selesaikan misi, dan kumpulkan badge! Naik level dan bersaing di leaderboard!',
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
                      s.tr('Back to Leaderboard', 'Kembali ke Leaderboard'),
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
  static final GlobalKey _xpSystemKey = GlobalKey();
  static final GlobalKey _missionKey = GlobalKey();
  static final GlobalKey _badgeKey = GlobalKey();
  static final GlobalKey _leaderboardKey = GlobalKey();
  static final GlobalKey _supporterKey = GlobalKey();
  static final GlobalKey _seasonKey = GlobalKey();
  static final GlobalKey _coinKey = GlobalKey();

  void _scrollToSection(BuildContext context, GlobalKey key) {
    Scrollable.ensureVisible(key.currentContext!, duration: const Duration(milliseconds: 500), curve: Curves.easeInOut);
  }

  Widget _buildSectionTitle(String title, IconData icon, Color color, {Key? key}) {
    return Row(
      key: key,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, size: 20, color: color),
        ),
        const SizedBox(width: 12),
        Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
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
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(10)),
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
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.3)),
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

  Widget _buildXpActivityCard(
    ThemeData theme,
    IconData icon,
    String activity,
    String xp,
    String limit,
    Color color,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(8)),
            child: Text(
              xp,
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: color),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, size: 18, color: color),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(activity, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(limit, style: TextStyle(fontSize: 11, color: Colors.grey[600])),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMissionTypeCard(
    ThemeData theme,
    IconData icon,
    String title,
    String subtitle,
    List<String> missions,
    String total,
    Color color,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(subtitle, style: TextStyle(fontSize: 12, color: Colors.grey[600])),
          const SizedBox(height: 12),
          ...missions.map(
            (mission) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Icon(Icons.check_circle_outline, size: 16, color: color),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(mission, style: TextStyle(fontSize: 13, color: Colors.grey[700])),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(8)),
            child: Text(
              total,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: color),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBadgeCategoryCard(ThemeData theme, IconData icon, String title, List<String> badges, Color color) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: color),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...badges.map(
            (badge) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Icon(Icons.star, size: 14, color: color),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(badge, style: TextStyle(fontSize: 13, color: Colors.grey[700])),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLeaderboardCard(
    ThemeData theme,
    IconData icon,
    String title,
    String description,
    String reward,
    Color color,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(description, style: TextStyle(fontSize: 13, color: Colors.grey[700])),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(8)),
            child: Text(
              reward,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDailyRewardCard(ThemeData theme, String title, List<String> rewards, String bonus, Color color) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color),
          ),
          const SizedBox(height: 12),
          ...rewards.map(
            (reward) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Icon(Icons.check_circle, size: 16, color: color),
                  const SizedBox(width: 8),
                  Text(reward, style: TextStyle(fontSize: 13, color: Colors.grey[700])),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
            child: Row(
              children: [
                Icon(Icons.card_giftcard, size: 18, color: color),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(bonus, style: TextStyle(fontSize: 12, color: Colors.grey[700], height: 1.4)),
                ),
              ],
            ),
          ),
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
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color),
          ),
          const SizedBox(height: 10),
          ...tips.map(
            (tip) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.check_circle_outline, size: 16, color: color),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(tip, style: TextStyle(fontSize: 13, color: Colors.grey[700], height: 1.4)),
                  ),
                ],
              ),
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
        border: Border.all(color: Colors.grey.withValues(alpha: 0.2)),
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

  Widget _buildSupporterLevelCard(
    ThemeData theme,
    IconData icon,
    String level,
    String requirement,
    String benefit,
    Color color,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(8)),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18, color: color),
                const SizedBox(width: 6),
                Text(level, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  requirement,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: color),
                ),
                const SizedBox(height: 2),
                Text(benefit, style: TextStyle(fontSize: 11, color: Colors.grey[600])),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSeasonInfoCard(
    ThemeData theme,
    IconData icon,
    String title,
    String value,
    String description,
    Color color,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(8)),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.grey[800]),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: color),
                ),
                const SizedBox(height: 4),
                Text(description, style: TextStyle(fontSize: 12, color: Colors.grey[600])),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCoinMethodRow(IconData icon, String method, String description, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  method,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.grey[800]),
                ),
                const SizedBox(height: 2),
                Text(description, style: TextStyle(fontSize: 12, color: Colors.grey[600])),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
