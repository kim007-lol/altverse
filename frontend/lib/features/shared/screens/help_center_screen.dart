import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/l10n/app_strings.dart';

class HelpCenterScreen extends StatefulWidget {
  const HelpCenterScreen({super.key});

  @override
  State<HelpCenterScreen> createState() => _HelpCenterScreenState();
}

class _HelpCenterScreenState extends State<HelpCenterScreen> {
  static const String _websiteUrl = 'https://altverse.web.id';
  static const String _emailContact = 'support@altverse.web.id';

  List<_FaqItem> _faqs(AppStrings s) => [
    _FaqItem(
      question: s.tr('How do I unlock a locked episode?', 'Bagaimana cara membuka episode terkunci?'),
      answer: s.tr(
        'Locked episodes require coins to unlock. Top up your coin balance via the Wallet screen, then tap the locked episode to purchase access. Coins do not expire; any episode you unlock stays accessible forever on your account.',
        'Episode terkunci membutuhkan koin untuk dibuka. Isi ulang saldo koin melalui halaman Dompet, lalu ketuk episode terkunci untuk membeli akses. Koin tidak kedaluwarsa dan episode yang sudah dibuka tetap bisa dibaca selamanya di akunmu.',
      ),
    ),
    _FaqItem(
      question: s.tr('How does the XP and leveling system work?', 'Bagaimana sistem XP dan level bekerja?'),
      answer: s.tr(
        'You earn XP by reading episodes, completing daily missions, and engaging with content (likes, comments). Each season resets the leaderboard. Your total level (shown on your profile) never resets; only the seasonal rank does.',
        'Kamu mendapatkan XP dengan membaca episode, menyelesaikan misi harian, dan berinteraksi dengan konten (suka, komentar). Setiap musim papan peringkat direset. Level totalmu di profil tidak pernah direset, hanya peringkat musim saja.',
      ),
    ),
    _FaqItem(
      question: s.tr('What are Supporter tiers?', 'Apa itu tier Supporter?'),
      answer: s.tr(
        'Supporter tiers (Bronze -> Silver -> Gold -> Diamond) are determined by how many coins you have spent on authors in the current season. Higher tiers unlock a badge displayed next to your name on leaderboards and author supporter lists.',
        'Tier Supporter (Bronze -> Silver -> Gold -> Diamond) ditentukan dari jumlah koin yang kamu gunakan untuk mendukung author di musim berjalan. Tier lebih tinggi membuka lencana di samping namamu pada papan peringkat dan daftar pendukung author.',
      ),
    ),
    _FaqItem(
      question: s.tr('How do I complete missions?', 'Bagaimana cara menyelesaikan misi?'),
      answer: s.tr(
        'Open Missions from the mission shortcut in the app. Active missions track your progress automatically as you use the app. Once a mission reaches 100%, tap "Claim" to collect your XP and coin rewards. Some missions reset daily.',
        'Buka Misi dari pintasan misi di aplikasi. Misi aktif otomatis mencatat progresmu saat menggunakan aplikasi. Setelah mencapai 100%, ketuk "Klaim" untuk mengambil hadiah XP dan koin. Sebagian misi direset setiap hari.',
      ),
    ),
    _FaqItem(
      question: s.tr('Can I withdraw my author earnings?', 'Apakah pendapatan kreator bisa ditarik?'),
      answer: s.tr(
        'Authors can request a withdrawal from the Author Dashboard -> Wallet section once their balance meets the minimum threshold. Withdrawals are processed manually by the admin team within 1-3 business days.',
        'Kreator dapat mengajukan penarikan dari Dasbor Kreator -> Dompet setelah saldo memenuhi batas minimum. Penarikan diproses secara manual oleh tim admin dalam 1-3 hari kerja.',
      ),
    ),
    _FaqItem(
      question: s.tr('Why is my coin balance not updating?', 'Mengapa saldo koin belum bertambah?'),
      answer: s.tr(
        'Top-ups use manual QRIS. After paying, upload your payment screenshot, then use the WhatsApp Admin button to confirm. Your balance updates after verification; pull to refresh Wallet. Do not pay the same order again while verification is pending.',
        'Isi ulang menggunakan QRIS manual. Setelah membayar, unggah bukti pembayaran lalu gunakan tombol WhatsApp Admin untuk konfirmasi. Saldo bertambah setelah verifikasi; tarik ke bawah untuk memuat ulang Dompet. Jangan bayar ulang pesanan yang masih diverifikasi.',
      ),
    ),
    _FaqItem(
      question: s.tr('How do I report inappropriate content?', 'Bagaimana cara melaporkan konten tidak pantas?'),
      answer: s.tr(
        'On any series or episode page, tap the three-dot menu and select "Report". Submitted reports are reviewed by moderators within 24 hours. You can track your submitted reports under Profile -> My Reports.',
        'Pada halaman series atau episode mana pun, ketuk menu titik tiga lalu pilih "Laporkan". Laporan yang masuk ditinjau moderator dalam 24 jam. Kamu dapat memantau laporanmu di Profil -> Laporan Saya.',
      ),
    ),
  ];

  final Map<int, bool> _expanded = {};

  Future<void> _openWebsite() async {
    final uri = Uri.parse(_websiteUrl);
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.strings.tr('Could not open website', 'Tidak dapat membuka situs web'))),
        );
      }
    }
  }

  Future<void> _sendEmail() async {
    final uri = Uri(scheme: 'mailto', path: _emailContact, queryParameters: {
      'subject': 'AltVerse Support Request',
    });
    if (!await launchUrl(uri)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.strings.tr('Send email to $_emailContact', 'Kirim email ke $_emailContact'))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = context.strings;
    final faqs = _faqs(s);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(s.helpCenterTitle),
        centerTitle: false,
        elevation: 0,
        backgroundColor: theme.scaffoldBackgroundColor,
        surfaceTintColor: Colors.transparent,
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        children: [
          // ─── Banner ───────────────────────────────────
          Container(
            padding: const EdgeInsets.all(20),
            margin: const EdgeInsets.only(bottom: 20),
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [theme.primaryColor.withAlpha(20), theme.primaryColor.withAlpha(5)]),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: theme.primaryColor.withAlpha(40)),
            ),
            child: Row(
              children: [
                Icon(Icons.support_agent_rounded, size: 40, color: theme.primaryColor),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.tr('How can we help?', 'Ada yang bisa kami bantu?'),
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        s.tr(
                          'Browse the FAQ below or reach us via our official website or email.',
                          'Jelajahi FAQ di bawah atau hubungi kami melalui situs web resmi atau email.',
                        ),
                        style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // ─── FAQ ──────────────────────────────────────
          Padding(
            padding: const EdgeInsets.only(bottom: 8, left: 4),
            child: Text(
              s.tr('FREQUENTLY ASKED QUESTIONS', 'PERTANYAAN YANG SERING DIAJUKAN'),
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.2, color: theme.primaryColor),
            ),
          ),
          ...List.generate(faqs.length, (i) {
            final isOpen = _expanded[i] ?? false;
            final faq = faqs[i];
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: isOpen ? theme.primaryColor.withAlpha(60) : Colors.grey.withAlpha(30)),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => setState(() => _expanded[i] = !isOpen),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              faq.question,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: isOpen ? theme.primaryColor : theme.textTheme.bodyLarge?.color,
                              ),
                            ),
                          ),
                          Icon(
                            isOpen ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                            color: isOpen ? theme.primaryColor : Colors.grey[400],
                            size: 22,
                          ),
                        ],
                      ),
                      if (isOpen) ...[
                        const SizedBox(height: 10),
                        Text(
                          faq.answer,
                          style: TextStyle(fontSize: 13, color: Colors.grey[600], height: 1.5),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          }),

          const SizedBox(height: 16),

          // ─── Contact ──────────────────────────────────
          Padding(
            padding: const EdgeInsets.only(bottom: 8, left: 4),
            child: Text(
              s.tr('CONTACT US', 'HUBUNGI KAMI'),
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.2, color: theme.primaryColor),
            ),
          ),
          _buildContactTile(
            theme: theme,
            icon: Icons.language_rounded,
            iconColor: Colors.orange[400]!,
            title: s.tr('Official Website', 'Website Resmi'),
            subtitle: 'altverse.web.id',
            onTap: _openWebsite,
          ),
          _buildContactTile(
            theme: theme,
            icon: Icons.email_outlined,
            iconColor: Colors.blue[400]!,
            title: s.tr('Email Support', 'Dukungan Email'),
            subtitle: _emailContact,
            onTap: _sendEmail,
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _buildContactTile({
    required ThemeData theme,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.grey.withAlpha(30)),
      ),
      child: ListTile(
        onTap: onTap,
        leading: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(color: iconColor.withAlpha(20), borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, color: iconColor, size: 20),
        ),
        title: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        subtitle: Text(subtitle, style: TextStyle(fontSize: 12, color: Colors.grey[500])),
        trailing: Icon(Icons.open_in_new_rounded, color: Colors.grey[400], size: 18),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}

class _FaqItem {
  final String question;
  final String answer;
  const _FaqItem({required this.question, required this.answer});
}
